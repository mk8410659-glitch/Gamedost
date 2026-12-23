const axios = require('axios');
const { DateTime } = require('luxon');
const connectMongo = require('../admin/middlewares/connectMongo');
const AlertConfig = require('../admin/models/alertConfig');
const PayoutRecord = require('../admin/models/payoutRecord');

function escapeHtml(str) {
    return String(str || '')
        .replace(/&/g, '&amp;')
        .replace(/</g, '&lt;')
        .replace(/>/g, '&gt;');
}

function getIstTimestamp() {
    return DateTime.now().setZone('Asia/Kolkata').toFormat('dd LLL yyyy, hh:mm:ss a') + ' IST';
}

const DEFAULT_TEMPLATES = {
    dailyTaskAdded: [
        '🎯 <b>New Daily Task Added!</b>',
        '',
        '📌 <b>Task:</b> {taskName}',
        '🪙 <b>Reward:</b> <b>{coins} Coins</b>',
        '📂 <b>Category:</b> {category}',
        '📦 <b>Package:</b> <code>{package}</code>',
        '🌍 <b>Countries:</b> {countries}',
        '⚡ <b>Status:</b> {status}',
        '',
        '🕒 <i>{time}</i>',
    ].join('\n'),
    pendingPaymentsCleared: [
        '✅ <b>All Pending Payments Cleared!</b>',
        '',
        '🎉 Sabhi pending withdrawal requests process ho chuke hain. Ab queue me <b>0 pending</b> payments bache hain.',
        '⚙️ <b>Action:</b> {action}',
        '',
        '🕒 <i>{time}</i>',
    ].join('\n'),
    maintenanceToggled: [
        '🛠️ <b>Maintenance Mode {statusBadge}</b>',
        '',
        '📡 <b>App Status:</b> {statusText}',
        '👥 <b>Excluded Test IDs:</b> {excludedCount}',
        '⏳ <b>Expected End:</b> {completedAt}',
        '',
        '🕒 <i>{time}</i>',
    ].join('\n'),
    appUpdatePublished: [
        '🚀 <b>New App Update Published!</b>',
        '',
        '🏷️ <b>Version:</b> <code>{version}</code>',
        '🔢 <b>Build Number:</b> <code>{buildNumber}</code>',
        '📝 <b>Message:</b> {message}',
        '',
        '🕒 <i>{time}</i>',
    ].join('\n'),
};

function applyTemplate(tpl, vars) {
    let out = String(tpl || '');
    for (const [key, val] of Object.entries(vars)) {
        const re = new RegExp(`\\{${key}\\}`, 'gi');
        out = out.replace(re, String(val ?? ''));
    }
    return out;
}

function buildAlertMessage(type, data = {}, customTemplate = '') {
    const timeStr = getIstTimestamp();
    const tpl = (customTemplate && String(customTemplate).trim())
        ? String(customTemplate)
        : DEFAULT_TEMPLATES[type];

    switch (type) {
        case 'dailyTaskAdded': {
            const vars = {
                taskName: escapeHtml(data.offerName || 'New Task'),
                coins: Number(data.coins) || 0,
                category: escapeHtml(data.category || data.offerType || 'DailyTask'),
                package: escapeHtml(data.packageName || 'N/A'),
                countries: Array.isArray(data.country) && data.country.length
                    ? escapeHtml(data.country.join(', '))
                    : escapeHtml(data.country || 'GLOBAL'),
                status: data.enabled !== false ? '🟢 Enabled' : '⚪ Paused',
                time: timeStr,
            };
            return applyTemplate(tpl, vars);
        }

        case 'pendingPaymentsCleared': {
            const vars = {
                action: escapeHtml(data.actionLabel || 'Admin Payout Processing'),
                time: timeStr,
            };
            return applyTemplate(tpl, vars);
        }

        case 'maintenanceToggled': {
            const isOn = Boolean(data.enabled);
            const excludedCount = Array.isArray(data.excludedUserIds) ? data.excludedUserIds.length : 0;
            const completedAt = isOn && data.completedAt
                ? DateTime.fromJSDate(new Date(data.completedAt)).setZone('Asia/Kolkata').toFormat('dd LLL yyyy, hh:mm a') + ' IST'
                : (isOn ? 'Not specified' : 'N/A');
            const vars = {
                statusBadge: isOn ? 'ENABLED 🔴' : 'DISABLED 🟢',
                statusText: isOn ? 'Under Maintenance (Users Blocked)' : 'Live & Active for All Users',
                excludedCount,
                completedAt: escapeHtml(completedAt),
                time: timeStr,
            };
            return applyTemplate(tpl, vars);
        }

        case 'appUpdatePublished': {
            const vars = {
                version: escapeHtml(data.currentVersion || 'N/A'),
                buildNumber: Number(data.currentBuildNumber) || 0,
                message: escapeHtml(data.message || 'New update available on Play Store!'),
                time: timeStr,
            };
            return applyTemplate(tpl, vars);
        }

        case 'test':
        default:
            return [
                '🔔 <b>Game Dost — Test Alert</b>',
                '',
                '✅ Telegram Bot Token aur Group/Channel Chat ID bilkul sahi kaam kar rahe hain!',
                '',
                `🕒 <i>${timeStr}</i>`,
            ].join('\n');
    }
}

async function postToTelegram(botToken, chatId, htmlText) {
    const res = await axios.post(
        `https://api.telegram.org/bot${botToken}/sendMessage`,
        {
            chat_id: chatId,
            text: htmlText,
            parse_mode: 'HTML',
            disable_web_page_preview: true,
        },
        { timeout: 15000 }
    );
    return Boolean(res.data && res.data.ok);
}

async function sendTelegramAlert(type, data = {}, { forceTest = false } = {}) {
    try {
        await connectMongo();
        const cfg = await AlertConfig.findOne({ key: 'alertsConfig' }).lean();
        if (!cfg) return { success: false, message: 'AlertConfig not configured' };

        const botToken = String(cfg.telegramBotToken || '').trim();
        const chatId = String(cfg.telegramChatId || '').trim();
        if (!botToken || !chatId) {
            return { success: false, message: 'Telegram Bot Token or Chat ID missing' };
        }

        if (!forceTest) {
            const enabled = Boolean(cfg.alerts && cfg.alerts[type]);
            if (!enabled) {
                return { success: false, skipped: true, message: `Alert '${type}' is disabled` };
            }
        }

        const customTemplate = (!forceTest && cfg.templates && cfg.templates[type]) ? cfg.templates[type] : '';
        const htmlText = buildAlertMessage(forceTest ? 'test' : type, data, customTemplate);
        const ok = await postToTelegram(botToken, chatId, htmlText);

        await AlertConfig.updateOne(
            { key: 'alertsConfig' },
            {
                $set: {
                    lastAlertAt: new Date(),
                    lastAlertType: forceTest ? 'test' : type,
                    lastAlertStatus: ok ? 'success' : 'error',
                    lastAlertMessage: ok ? `Sent to ${chatId}` : 'Telegram API returned ok=false',
                }
            }
        ).catch(() => {});

        return {
            success: ok,
            message: ok ? `Alert sent to Telegram (${chatId})!` : 'Telegram API returned ok=false',
        };
    } catch (err) {
        const errMsg = err?.response?.data?.description || err?.message || 'Telegram alert failed';
        await AlertConfig.updateOne(
            { key: 'alertsConfig' },
            {
                $set: {
                    lastAlertAt: new Date(),
                    lastAlertType: forceTest ? 'test' : type,
                    lastAlertStatus: 'error',
                    lastAlertMessage: errMsg,
                }
            }
        ).catch(() => {});
        return { success: false, message: errMsg };
    }
}

async function checkAndNotifyPendingPaymentsCleared(actionLabel = 'Payout Processed') {
    try {
        await connectMongo();
        const remaining = await PayoutRecord.countDocuments({
            status: { $in: ['pending', 'inprogress', 'in_progress', 'processing_lock', /^pending$/i, /^inprogress$/i, /^in_progress$/i] }
        });
        if (remaining === 0) {
            await sendTelegramAlert('pendingPaymentsCleared', { actionLabel });
        }
    } catch (err) {
        console.warn('⚠️ [AlertService] checkAndNotifyPendingPaymentsCleared error:', err?.message);
    }
}

module.exports = {
    DEFAULT_TEMPLATES,
    sendTelegramAlert,
    checkAndNotifyPendingPaymentsCleared,
};
