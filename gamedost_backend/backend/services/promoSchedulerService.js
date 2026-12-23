const cron = require('node-cron');
const axios = require('axios');
const { DateTime } = require('luxon');
const connectMongo = require('../admin/middlewares/connectMongo');
const PromoCode = require('../admin/models/promoCode');
const PromoScheduler = require('../admin/models/promoScheduler');

let cronStarted = false;

async function generateUniquePromoCode(appName, prefix = 'EG2') {
    const cleanPrefix = String(prefix || 'EG2').toUpperCase().replace(/[^A-Z0-9]/g, '').slice(0, 8) || 'EG2';
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    for (let attempt = 0; attempt < 15; attempt++) {
        let suffix = '';
        for (let i = 0; i < 5; i++) {
            suffix += chars.charAt(Math.floor(Math.random() * chars.length));
        }
        const candidate = `${cleanPrefix}${suffix}`;
        const exists = await PromoCode.exists({ appName, code: candidate });
        if (!exists) return candidate;
    }
    return `${cleanPrefix}${Date.now().toString().slice(-5)}`;
}

function formatTelegramMessage(template, { code, reward, maxRedemptions, appName }) {
    const defaultTpl = '🎁 New Promo Code Alert!\n\n🔑 Code: {code}\n🪙 Reward: {coins} Coins\n👥 Valid for: First {maxUsers} Users\n\nRedeem now in Game Dost app!';
    const tpl = (template && String(template).trim()) ? String(template) : defaultTpl;
    return tpl
        .replace(/\{code\}/gi, code)
        .replace(/\{coins\}/gi, String(reward))
        .replace(/\{reward\}/gi, String(reward))
        .replace(/\{maxUsers\}/gi, String(maxRedemptions))
        .replace(/\{maxRedemptions\}/gi, String(maxRedemptions))
        .replace(/\{appName\}/gi, String(appName || 'gamedost'));
}

async function executePromoSchedule(schedulerDoc, { isTest = false } = {}) {
    await connectMongo();
    const appName = String(schedulerDoc.appName || '').trim();
    const botToken = String(schedulerDoc.telegramBotToken || '').trim();
    const chatId = String(schedulerDoc.telegramChatId || '').trim();
    const reward = Math.max(1, Number(schedulerDoc.reward) || 50);
    const maxRedemptions = Math.max(1, Number(schedulerDoc.maxRedemptions) || 100);

    if (!appName) {
        return { success: false, message: 'appName is required' };
    }
    if (!botToken || !chatId) {
        return { success: false, message: 'Telegram Bot Token and Chat ID are required' };
    }

    const code = await generateUniquePromoCode(appName, schedulerDoc.codePrefix || 'EG2');
    const expiryHours = Math.max(0, Number(schedulerDoc.expiryHours) || 0);
    let expiresAt = null;
    if (schedulerDoc.expiresAt) {
        const d = new Date(schedulerDoc.expiresAt);
        if (!isNaN(d.getTime())) expiresAt = d;
    } else if (expiryHours > 0) {
        expiresAt = new Date(Date.now() + expiryHours * 60 * 60 * 1000);
    }

    await PromoCode.create({
        appName,
        code,
        reward,
        maxRedemptions,
        redeemedCount: 0,
        currentUses: 0,
        usedUsers: [],
        active: true,
        installRequired: Boolean(schedulerDoc.installRequired),
        timerSeconds: Number(schedulerDoc.timerSeconds) > 0 ? Number(schedulerDoc.timerSeconds) : 30,
        targetPackage: String(schedulerDoc.targetPackage || '').trim(),
        installUrl: String(schedulerDoc.installUrl || '').trim(),
        enable2x: Boolean(schedulerDoc.enable2x),
        adProvider: String(schedulerDoc.adProvider || 'rewarded').trim().toLowerCase(),
        instructions: String(schedulerDoc.instructions || '').trim(),
        expiresAt,
    });

    const text = formatTelegramMessage(schedulerDoc.messageTemplate, {
        code,
        reward,
        maxRedemptions,
        appName,
    });

    let tgOk = false;
    let tgMessage = '';
    try {
        const tgRes = await axios.post(
            `https://api.telegram.org/bot${botToken}/sendMessage`,
            { chat_id: chatId, text, parse_mode: 'HTML' },
            { timeout: 15000 }
        );
        tgOk = Boolean(tgRes.data && tgRes.data.ok);
        tgMessage = tgOk ? `Sent to Telegram (${chatId})` : 'Telegram API returned ok=false';
    } catch (err) {
        tgOk = false;
        tgMessage = err?.response?.data?.description || err?.message || 'Telegram send failed';
    }

    const todayIst = DateTime.now().setZone('Asia/Kolkata').toISODate();
    const updateFields = {
        lastGeneratedCode: code,
        lastRunStatus: tgOk ? 'success' : 'error',
        lastRunMessage: tgMessage,
        lastRunAt: new Date(),
    };
    if (!isTest && tgOk) {
        updateFields.lastRunDateStr = todayIst;
    }

    await PromoScheduler.updateOne({ _id: schedulerDoc._id }, { $set: updateFields }).catch(() => {});

    return {
        success: tgOk,
        code,
        message: tgOk
            ? `Promo ${code} created & sent to Telegram!`
            : `Promo ${code} created in DB, but Telegram failed: ${tgMessage}`,
    };
}

function startPromoSchedulerCron() {
    if (cronStarted) return;
    cronStarted = true;

    cron.schedule('* * * * *', async () => {
        try {
            await connectMongo();
            const nowIst = DateTime.now().setZone('Asia/Kolkata');
            const currentHHmm = nowIst.toFormat('HH:mm');
            const todayStr = nowIst.toISODate();

            const dueSchedulers = await PromoScheduler.find({
                enabled: true,
                scheduleTime: currentHHmm,
                lastRunDateStr: { $ne: todayStr },
            }).lean();

            for (const doc of dueSchedulers) {
                // Atomically claim today's run before executing to avoid duplicate runs
                const claimed = await PromoScheduler.findOneAndUpdate(
                    { _id: doc._id, lastRunDateStr: { $ne: todayStr } },
                    { $set: { lastRunDateStr: todayStr } },
                    { new: true }
                ).lean();

                if (claimed) {
                    executePromoSchedule(claimed, { isTest: false })
                        .then(r => console.log(`🤖 [PromoScheduler] ${claimed.appName}: ${r.message}`))
                        .catch(e => console.error(`🔥 [PromoScheduler] ${claimed.appName} error:`, e?.message));
                }
            }
        } catch (err) {
            console.error('🔥 [PromoScheduler] Cron tick error:', err?.message);
        }
    }, { timezone: 'Asia/Kolkata' });

    console.log('🤖 Promo Scheduler Cron initialized (Asia/Kolkata)');
}

module.exports = {
    executePromoSchedule,
    startPromoSchedulerCron,
};
