let currentLookupContext = {
    appName: '',
    queryInput: '',
    userId: '',
    email: '',
    referralCode: '',
};

function openUserLookupModal(defaultQuery = '') {
    const selectedApp = String(document.getElementById('appSelect')?.value || '').trim();
    if (!selectedApp) {
        if (typeof showAlert === 'function') {
            showAlert('Please select an app first.');
        } else {
            alert('Please select an app first.');
        }
        return;
    }
    const query = prompt('Enter User Email, User ID, or Referral Code to search:', defaultQuery);
    if (query && query.trim()) {
        if (typeof openUserProfile === 'function') {
            openUserProfile(query.trim(), selectedApp, 'auto');
        }
    }
}

function escapeHtml(str) {
    if (str === undefined || str === null) return '';
    return String(str)
        .replace(/&/g, '&amp;')
        .replace(/</g, '&lt;')
        .replace(/>/g, '&gt;')
        .replace(/"/g, '&quot;');
}

function showUserActionFeedback(message, type = 'info') {
    const el = document.getElementById('user-action-feedback');
    if (!el) return;
    el.className = `user-action-feedback ${type}`;
    el.textContent = String(message || '');
}

async function parseActionResponse(res) {
    const contentType = String(res.headers.get('content-type') || '').toLowerCase();

    if (contentType.includes('application/json')) {
        const json = await res.json();
        return {
            ok: res.ok && json?.success !== false,
            message: json?.message || '',
            json,
        };
    }

    const text = await res.text();
    return {
        ok: res.ok,
        message: text || '',
        json: null,
    };
}

async function postUserAction(url, payload) {
    const res = await fetch(url, {
        method: 'POST',
        headers: { 
            'Content-Type': 'application/json',
            'Accept': 'application/json',
            'X-Requested-With': 'XMLHttpRequest'
        },
        body: JSON.stringify(payload || {}),
    });

    const parsed = await parseActionResponse(res);
    if (!parsed.ok) throw new Error(parsed.message || 'Request failed');
    return parsed;
}

function getLookupIdentifierForRefresh() {
    if (currentLookupContext.userId) {
        return { value: currentLookupContext.userId, type: 'userId' };
    }
    if (currentLookupContext.email) {
        return { value: currentLookupContext.email, type: 'auto' };
    }
    return { value: currentLookupContext.queryInput, type: 'auto' };
}

async function refreshCurrentLookupModal() {
    const id = getLookupIdentifierForRefresh();
    if (!id.value || !currentLookupContext.appName) return;
    await openUserProfile(id.value, currentLookupContext.appName, id.type);
}

function resolveLookupRecipient() {
    return String(currentLookupContext.email || '').trim() || String(currentLookupContext.userId || '').trim();
}

function getLookupAttempts(input, type) {
    const trimmedInput = String(input || '').trim();
    if (!trimmedInput) return [];

    if (type === 'userId') return [{ key: 'userId', value: trimmedInput }];
    if (type === 'email') return [{ key: 'email', value: trimmedInput }];
    if (type === 'referCode') return [{ key: 'referCode', value: trimmedInput }];

    const isEmail = /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(trimmedInput);
    if (isEmail) return [{ key: 'email', value: trimmedInput }];

    // Auto mode: try userId first, then referral code.
    return [
        { key: 'userId', value: trimmedInput },
        { key: 'referCode', value: trimmedInput },
    ];
}

function shouldTryNextLookupAttempt(result, statusCode) {
    if (result?.success) return false;
    if (statusCode === 404) return true;
    const message = String(result?.message || '').toLowerCase();
    return message.includes('not found');
}

// Function to open popup from anywhere
async function openUserProfile(input, appName, type = 'auto', orderId = '') {
    const modalBody = document.getElementById('user-modal-body');
    document.getElementById('user-modal').classList.add('show');

    currentLookupContext.appName = String(appName || '').trim();
    currentLookupContext.queryInput = String(input || '').trim();

    if (type === 'userId') {
        currentLookupContext.userId = String(input || '').trim();
    }

    if (!input || !appName) {
        modalBody.innerHTML = '<div class="user-modal-message error">Invalid input or app name</div>';
        return;
    }

    modalBody.innerHTML = '<div class="user-modal-message loading">Loading user profile...</div>';

    try {
        const attempts = getLookupAttempts(input, type);
        let json = null;
        let finalErrorMessage = 'User not found';

        for (const attempt of attempts) {
            let url = `/get-user-data?app=${encodeURIComponent(appName)}&${attempt.key}=${encodeURIComponent(attempt.value)}`;
            if (orderId) {
                url += `&orderId=${encodeURIComponent(orderId)}`;
            }

            const res = await fetch(url, {
                headers: {
                    'Accept': 'application/json',
                    'X-Requested-With': 'XMLHttpRequest'
                }
            });

            let data = null;
            const contentType = String(res.headers.get('content-type') || '').toLowerCase();
            if (contentType.includes('application/json')) {
                data = await res.json();
            } else {
                const text = await res.text();
                data = {
                    success: false,
                    message: res.status === 403 ? 'Access denied: missing permission' : (text || `HTTP error ${res.status}`)
                };
            }

            if (data?.success) {
                json = data;
                break;
            }

            finalErrorMessage = data?.message || finalErrorMessage;
            if (!shouldTryNextLookupAttempt(data, res.status)) {
                break;
            }
        }

        if (!json || !json.success) {
            modalBody.innerHTML = `<div class="user-modal-message error">${finalErrorMessage}</div>`;
            return;
        }

        currentLookupContext.userId = String(json?.user?.userId || currentLookupContext.userId || '');
        currentLookupContext.email = String(json?.user?.email || currentLookupContext.email || '');
        currentLookupContext.referralCode = String(json?.user?.referralCode || '');

        renderUserModalInternal(json);

    } catch (e) {
        console.error(e);
        modalBody.innerHTML = `<div class="user-modal-message error">Error: ${e.message}</div>`;
    }
}

function closeUserModal() {
    document.getElementById('user-modal').classList.remove('show');
}

async function addAppBonusFromPopup() {
    try {
        const payoutInput = document.getElementById('app-bonus-payout');
        const payout = Number(payoutInput?.value);
        const recipient = resolveLookupRecipient();

        if (!currentLookupContext.appName) throw new Error('App not selected');
        if (!recipient) throw new Error('User email/userId missing');
        if (!Number.isFinite(payout) || payout <= 0) throw new Error('Enter valid payout (> 0)');

        showUserActionFeedback('Adding app bonus...', 'loading');
        const result = await postUserAction('/add-app-bonus', {
            email: recipient,
            userId: currentLookupContext.userId,
            payout,
            selectedApp: currentLookupContext.appName,
        });

        showUserActionFeedback(result.message || 'App bonus added successfully', 'success');
        if (payoutInput) payoutInput.value = '';
        await refreshCurrentLookupModal();
    } catch (error) {
        console.error(error);
        showUserActionFeedback(error.message || 'Failed to add app bonus', 'error');
    }
}

async function deductCoinsFromPopup() {
    try {
        const payoutInput = document.getElementById('coins-deduct-payout');
        const reasonInput = document.getElementById('coins-deduct-reason');
        const payout = Number(payoutInput?.value);
        const reason = String(reasonInput?.value || '').trim();
        const recipient = resolveLookupRecipient();

        if (!currentLookupContext.appName) throw new Error('App not selected');
        if (!recipient) throw new Error('User email/userId missing');
        if (!Number.isFinite(payout) || payout <= 0) throw new Error('Enter valid payout (> 0)');

        showUserActionFeedback('Deducting coins...', 'loading');
        const result = await postUserAction('/deduct-user-coins', {
            email: recipient,
            userId: currentLookupContext.userId,
            payout,
            reason,
            selectedApp: currentLookupContext.appName,
        });

        showUserActionFeedback(result.message || 'Coins deducted successfully', 'success');
        if (payoutInput) payoutInput.value = '';
        if (reasonInput) reasonInput.value = '';
        await refreshCurrentLookupModal();
    } catch (error) {
        console.error(error);
        showUserActionFeedback(error.message || 'Failed to deduct coins', 'error');
    }
}

async function updateBlockFromPopup(block) {
    try {
        const reasonInput = document.getElementById('block-reason');
        const reason = String(reasonInput?.value || '').trim();
        const recipient = resolveLookupRecipient();

        if (!currentLookupContext.appName) throw new Error('App not selected');
        if (!recipient) throw new Error('User email/userId missing');
        if (block && !reason) throw new Error('Reason is required for blocking account');

        showUserActionFeedback(block ? 'Blocking account...' : 'Unblocking account...', 'loading');
        const result = await postUserAction('/block-user', {
            email: recipient,
            userId: currentLookupContext.userId,
            selectedApp: currentLookupContext.appName,
            reason,
            block: !!block,
        });

        showUserActionFeedback(result.message || 'Account state updated', 'success');
        if (reasonInput && !block) reasonInput.value = '';
        await refreshCurrentLookupModal();
    } catch (error) {
        console.error(error);
        showUserActionFeedback(error.message || 'Failed to update account state', 'error');
    }
}

async function updatePayoutBlockFromPopup(block) {
    try {
        const reasonInput = document.getElementById('payout-block-reason');
        const reason = String(reasonInput?.value || '').trim();
        const recipient = resolveLookupRecipient();

        if (!currentLookupContext.appName) throw new Error('App not selected');
        if (!recipient) throw new Error('User email/userId missing');
        if (block && !reason) throw new Error('Reason is required for blocking payouts');

        showUserActionFeedback(block ? 'Blocking payouts...' : 'Unblocking payouts...', 'loading');
        const result = await postUserAction('/block-payout', {
            email: recipient,
            userId: currentLookupContext.userId,
            selectedApp: currentLookupContext.appName,
            reason,
            block: !!block,
        });

        showUserActionFeedback(result.message || 'Payout block state updated', 'success');
        if (reasonInput && !block) reasonInput.value = '';
        await refreshCurrentLookupModal();
    } catch (error) {
        console.error(error);
        showUserActionFeedback(error.message || 'Failed to update payout block state', 'error');
    }
}

async function toggleAccountDeletedFromPopup(accountDeleted) {
    try {
        const reasonInput = document.getElementById('account-deleted-reason');
        const reason = String(reasonInput?.value || '').trim();
        const recipient = resolveLookupRecipient();

        if (!currentLookupContext.appName) throw new Error('App not selected');
        if (!recipient) throw new Error('User email/userId missing');
        if (accountDeleted && !reason) throw new Error('Reason is required to set account_deleted true');

        showUserActionFeedback('Updating account_deleted...', 'loading');
        const result = await postUserAction('/toggle-account-deleted', {
            email: recipient,
            userId: currentLookupContext.userId,
            selectedApp: currentLookupContext.appName,
            reason,
            account_deleted: !!accountDeleted,
        });

        showUserActionFeedback(result.message || 'account_deleted updated', 'success');
        if (reasonInput && !accountDeleted) reasonInput.value = '';
        await refreshCurrentLookupModal();
    } catch (error) {
        console.error(error);
        showUserActionFeedback(error.message || 'Failed to update account_deleted', 'error');
    }
}

async function deleteAccountDocFromPopup() {
    try {
        const recipient = resolveLookupRecipient();
        if (!currentLookupContext.appName) throw new Error('App not selected');
        if (!recipient) throw new Error('User email/userId missing');

        const ok = window.confirm('Delete full user account document? This cannot be undone.');
        if (!ok) return;

        showUserActionFeedback('Deleting user account document...', 'loading');
        const result = await postUserAction('/delete-user-account', {
            email: recipient,
            userId: currentLookupContext.userId,
            selectedApp: currentLookupContext.appName,
        });

        showUserActionFeedback(result.message || 'Account document deleted', 'success');
        setTimeout(() => {
            closeUserModal();
        }, 600);
    } catch (error) {
        console.error(error);
        showUserActionFeedback(error.message || 'Failed to delete account document', 'error');
    }
}


async function wipeAllUserDataFromPopup() {
    try {
        const recipient = resolveLookupRecipient();
        if (!currentLookupContext.appName) throw new Error('App not selected');
        if (!recipient) throw new Error('User email/userId missing');

        const ok1 = window.confirm('WARNING: Are you absolutely sure you want to WIPE all data for this user? This will delete the user document, all coins history, all payouts, all game logs, and their Firebase Auth login. THIS ACTION CANNOT BE UNDONE.');
        if (!ok1) return;

        const ok2 = window.confirm('FINAL CONFIRMATION: Double check if you really want to destroy this user account completely. Click OK to execute wipe.');
        if (!ok2) return;

        showUserActionFeedback('Wiping all user data completely...', 'loading');
        const result = await postUserAction('/wipe-user-data', {
            email: recipient,
            userId: currentLookupContext.userId,
            selectedApp: currentLookupContext.appName,
        });

        showUserActionFeedback(result.message || 'All user data wiped completely', 'success');
        setTimeout(() => {
            closeUserModal();
        }, 1500);
    } catch (error) {
        console.error(error);
        showUserActionFeedback(error.message || 'Failed to wipe user data', 'error');
    }
}

function formatLookupDate(value) {
    if (!value) return 'N/A';
    const date = new Date(value);
    if (Number.isNaN(date.getTime())) return 'N/A';
    return date.toLocaleString('en-IN', {
        timeZone: 'Asia/Kolkata',
        day: '2-digit',
        month: 'short',
        year: 'numeric',
        hour: '2-digit',
        minute: '2-digit',
        hour12: true
    });
}

window.toggleUserLookupEarning = function(headerEl) {
    const parent = headerEl.closest('.all-earn-accordion-item, .today-earn-accordion-item');
    if (!parent) return;
    const body = parent.querySelector('.all-earn-accordion-body, .today-earn-accordion-body');
    const arrow = parent.querySelector('.all-earn-arrow, .today-earn-arrow');
    if (!body) return;
    const isHidden = body.style.display === 'none' || getComputedStyle(body).display === 'none';
    if (isHidden) {
        body.style.display = 'block';
        if (arrow) arrow.textContent = '▲';
    } else {
        body.style.display = 'none';
        if (arrow) arrow.textContent = '▼';
    }
};

function renderUserModalInternal(data) {
    const {
        user = {},
        payoutHistory = [],
        rewardHistory = [],
        referralStats = {},
        conversionRate = 150,
        todayEarnings = { totalCoins: 0, items: [] },
        allEarnings = [],
    } = data || {};

    const rate = Number(conversionRate || data.coinValue || 150) > 0 ? Number(conversionRate || data.coinValue || 150) : 150;
    const fmt = (coins) => `₹${((Number(coins) || 0) / rate).toFixed(2)}`;
    const fmtCoins = (coins) => (Number(coins) || 0).toLocaleString('en-IN');
    const safePhoto = String(user.photoUrl || '').trim() || 'https://via.placeholder.com/120?text=User';
    const blocked = !!user.blocked;
    const payoutBlocked = !!user.payoutBlocked;
    const payoutBlockReason = user.payoutBlockReason || '';
    const accountDeleted = !!user.accountDeleted;

    // Today's Earnings breakdown
    const todayItems = Array.isArray(todayEarnings.items) ? todayEarnings.items : [];
    const todayTotal = Number(todayEarnings.totalCoins) || 0;
    const todayGems = Number(todayEarnings.totalGems) || 0;

    const isGameItem = (item) => {
        const label = String(item.label || item.taskName || item.gameId || item.provider || item.type || '');
        return item.type === 'game' || !!item.gameId || /^game/i.test(label) || /play[\s_-]?game/i.test(label) || /game/i.test(item.provider || '');
    };

    const gameTodayItems = todayItems.filter(isGameItem);
    const nonGameTodayItems = todayItems.filter(item => !isGameItem(item));

    let gameAccordionHtml = '';
    if (gameTodayItems.length > 0) {
        const sortedGames = [...gameTodayItems].sort((a, b) => new Date(b.timestamp || 0) - new Date(a.timestamp || 0));
        const totalGameCoins = sortedGames.reduce((acc, g) => acc + (Number(g.coins) || 0), 0);
        const totalGameGems = sortedGames.reduce((acc, g) => {
            const rawG = Number(g.gems) || 0;
            const isG = g.isGem || (Number(g.coins) === 0 && (g.rewardType === 'gem' || rawG !== 0));
            return acc + (rawG !== 0 ? rawG : (isG ? (Number(g.coins) || 0) : 0));
        }, 0);

        let gameSummaryVal = '';
        if (totalGameGems !== 0 && totalGameCoins === 0) {
            const isSpend = totalGameGems < 0;
            const color = isSpend ? '#ef4444' : '#06b6d4';
            gameSummaryVal = `<span class="coin-val" style="color: ${color}; font-weight: 700;">${isSpend ? '' : '+'}${totalGameGems.toLocaleString('en-IN')} 💎 <span style="font-size: 11px; opacity: 0.85; font-weight: 600;">(Gems)</span></span>`;
        } else if (totalGameCoins > 0) {
            const gemNote = totalGameGems !== 0 ? ` <span style="font-size: 10.5px; color: ${totalGameGems < 0 ? '#ef4444' : '#06b6d4'};">(${totalGameGems > 0 ? '+' : ''}${totalGameGems} 💎)</span>` : '';
            gameSummaryVal = `<span class="coin-val coin-earn">+${fmt(totalGameCoins)} <span style="font-size: 11px; opacity: 0.75; font-weight: 500;">(${fmtCoins(totalGameCoins)} c)</span>${gemNote}</span>`;
        } else {
            gameSummaryVal = `<span class="coin-val" style="color: #06b6d4; font-weight: 700;">+${totalGameGems} 💎</span>`;
        }

        const gameSubItemsHtml = sortedGames.map(g => {
            const coins = Number(g.coins) || 0;
            const rawGems = Number(g.gems) || 0;
            const isGem = g.isGem || (coins === 0 && (g.rewardType === 'gem' || rawGems !== 0 || /gems?/i.test(g.label || '')));
            const gemCount = rawGems !== 0 ? rawGems : (isGem ? coins : 0);
            const isSpend = gemCount < 0;
            const gameTitle = g.gameId || g.label || g.taskName || 'Game Play';

            let valHtml = '';
            if (isGem) {
                valHtml = `<span style="color: ${isSpend ? '#ef4444' : '#06b6d4'}; font-weight: 700; font-size: 11.5px;">${isSpend ? '' : '+'}${gemCount.toLocaleString('en-IN')} 💎</span>`;
            } else {
                const gemExtra = rawGems !== 0 ? ` <span style="font-size: 10px; color: ${rawGems < 0 ? '#ef4444' : '#06b6d4'};">(${rawGems > 0 ? '+' : ''}${rawGems} 💎)</span>` : '';
                valHtml = `<span class="coin-val coin-earn" style="font-size: 12px; font-weight: 700;">+${fmt(coins)} <span style="font-size: 10.5px; opacity: 0.8; font-weight: 500;">(${fmtCoins(coins)} c)</span>${gemExtra}</span>`;
            }

            return `
            <div style="display: flex; align-items: center; justify-content: space-between; padding: 7px 6px; border-bottom: 1px dashed #f1f5f9; background: #ffffff;">
                <div style="display: flex; flex-direction: column; gap: 2px;">
                    <span style="font-size: 11.5px; color: #1e293b; font-weight: 600;">
                        🎮 ${escapeHtml(gameTitle)}
                    </span>
                    <span style="font-size: 10.5px; color: #64748b; font-weight: 500; display: inline-flex; align-items: center; gap: 4px;">
                        🕒 ${formatLookupDate(g.timestamp)}
                    </span>
                    ${g.orderId ? `<span style="font-size: 10px; color: #94a3b8; font-family: monospace;">Ref: ${escapeHtml(g.orderId)}</span>` : ''}
                </div>
                <div style="text-align: right;">
                    ${valHtml}
                </div>
            </div>`;
        }).join('');

        gameAccordionHtml = `
            <li class="all-earn-accordion-item today-earn-accordion-item" style="list-style: none; border-bottom: 1px solid #e2e8f0; margin-bottom: 6px; border-radius: 8px; overflow: hidden; background: #f8fafc;">
                <div class="all-earn-accordion-header" onclick="toggleUserLookupEarning(this)" style="display: flex; align-items: center; justify-content: space-between; padding: 10px 8px; cursor: pointer; user-select: none; transition: background 0.15s ease;">
                    <div style="display: flex; align-items: center; gap: 6px; flex: 1; min-width: 0;">
                        <span class="provider-name" style="font-size: 13px; font-weight: 700; color: #1e293b; overflow: hidden; text-overflow: ellipsis; white-space: nowrap;">
                            🎮 Game Gems History
                        </span>
                        <span style="background: #e2e8f0; color: #475569; font-size: 10.5px; font-weight: 700; padding: 1px 6px; border-radius: 10px; flex-shrink: 0;">
                            ${sortedGames.length}
                        </span>
                    </div>
                    <div style="display: flex; align-items: center; gap: 8px; flex-shrink: 0;">
                        ${gameSummaryVal}
                        <span class="all-earn-arrow" style="font-size: 10px; color: #64748b; font-weight: 700; margin-left: 2px;">▼</span>
                    </div>
                </div>
                <div class="all-earn-accordion-body" style="display: none; background: #ffffff; border-top: 1px solid #e2e8f0; padding: 4px 6px;">
                    ${gameSubItemsHtml}
                </div>
            </li>`;
    }

    const nonGameListHtml = nonGameTodayItems.map((item) => {
        const label = item.label || item.taskName || item.appName || item.taskId || item.gameId || item.provider || item.type || 'Unknown';
        const coins = Number(item.coins) || 0;
        const rawGems = Number(item.gems) || 0;
        const isGem = item.isGem || (coins === 0 && (item.rewardType === 'gem' || rawGems !== 0 || /gems?/i.test(label)));
        const gemCount = rawGems !== 0 ? rawGems : (isGem ? coins : 0);
        const isSpend = gemCount < 0;
        const isSuperOffer = item.type === 'super_offer' || /super offer/i.test(label);
        const typeIcon = isGem ? '💎' : (isSuperOffer ? '⭐' : item.type === 'reward' ? '🎯' : item.type === 'daily_task' ? '📅' : item.type === 'task' ? '✅' : '💰');
        
        let valDisplay = '';
        if (isGem) {
            valDisplay = `<span class="coin-val" style="color: ${isSpend ? '#ef4444' : '#06b6d4'}; font-weight: 700;">${isSpend ? '' : '+'}${gemCount.toLocaleString('en-IN')} 💎 <span style="font-size: 11px; opacity: 0.85; font-weight: 600;">(Gems)</span></span>`;
        } else {
            let gemExtra = rawGems !== 0 ? ` <span style="font-size: 10.5px; color: ${rawGems < 0 ? '#ef4444' : '#06b6d4'};">(${rawGems > 0 ? '+' : ''}${rawGems} 💎)</span>` : '';
            valDisplay = `<span class="coin-val coin-earn">+${fmt(coins)} <span style="font-size: 11px; opacity: 0.75; font-weight: 500;">(${fmtCoins(coins)} c)</span>${gemExtra}</span>`;
        }

        const timeStr = formatLookupDate(item.timestamp);

        return `
            <li class="breakdown-item" style="padding: 10px 4px; display: flex; align-items: center; justify-content: space-between; border-bottom: 1px dashed #e2e8f0;">
                <div style="display: flex; flex-direction: column; gap: 3px;">
                    <span class="provider-name" style="font-size: 13px; font-weight: 700; color: #1e293b;">${typeIcon} ${escapeHtml(label)}</span>
                    <span style="font-size: 11px; color: #64748b; font-weight: 500; display: inline-flex; align-items: center; gap: 4px;">
                        🕒 ${timeStr}
                    </span>
                </div>
                <div style="text-align: right;">
                    ${valDisplay}
                </div>
            </li>`;
    }).join('');

    const todayEarningsList = (gameAccordionHtml || nonGameListHtml) ? `${gameAccordionHtml}${nonGameListHtml}` : '<li class="breakdown-item empty-row">No earnings today</li>';

    // All-time Earnings (from all collections - Expandable dropdowns date-wise)
    const allEarnList = allEarnings.length > 0 ? allEarnings.map((item) => {
        const coins = Number(item.coins) || 0;
        const rawGems = Number(item.gems) || 0;
        const isGem = item.isGem || (coins === 0 && (item.rewardType === 'gem' || rawGems !== 0 || /gems?/i.test(item.name)));
        const gemCount = rawGems !== 0 ? rawGems : (isGem ? coins : 0);
        const isSuperOffer = /super\s*offer/i.test(item.name);
        const isTask = /^task/i.test(item.name) || /daily/i.test(item.name);
        const isGame = /^game/i.test(item.name);
        const typeIcon = isGem ? '💎 ' : (isSuperOffer ? '⭐ ' : isTask ? '📅 ' : isGame ? '🎮 ' : '🎯 ');

        let valDisplay = '';
        if (isGem) {
            const isNegativeGem = gemCount < 0;
            const gemColor = isNegativeGem ? '#ef4444' : '#06b6d4';
            valDisplay = `<span class="coin-val" style="color: ${gemColor}; font-weight: 700;">${isNegativeGem ? '' : '+'}${gemCount.toLocaleString('en-IN')} 💎 <span style="font-size: 11px; opacity: 0.85; font-weight: 600;">(Gems)</span></span>`;
        } else {
            let gemExtra = rawGems !== 0 ? ` <span style="font-size: 10px; color: ${rawGems < 0 ? '#ef4444' : '#06b6d4'};">(${rawGems > 0 ? '+' : ''}${rawGems} 💎)</span>` : '';
            valDisplay = `<span class="coin-val coin-earn">+${fmt(coins)} <span style="font-size: 11px; opacity: 0.75; font-weight: 500;">(${fmtCoins(coins)} c)</span>${gemExtra}</span>`;
        }

        const subList = Array.isArray(item.items) && item.items.length > 0 ? item.items : [];
        const sortedSub = [...subList].sort((a, b) => new Date(b.timestamp || 0) - new Date(a.timestamp || 0));
        const subCount = sortedSub.length;

        const subItemsHtml = sortedSub.length > 0 ? sortedSub.map(sub => {
            const subCoins = Number(sub.coins) || 0;
            const subGems = Number(sub.gems) || 0;
            const subIsGem = sub.isGem || (subCoins === 0 && (sub.rewardType === 'gem' || subGems !== 0 || isGem));
            const subGemCount = subGems !== 0 ? subGems : (subIsGem ? subCoins : 0);

            let subValHtml = '';
            if (subIsGem) {
                const isSubNegativeGem = subGemCount < 0;
                const subGemColor = isSubNegativeGem ? '#ef4444' : '#06b6d4';
                subValHtml = `<span style="color: ${subGemColor}; font-weight: 700; font-size: 11.5px;">${isSubNegativeGem ? '' : '+'}${subGemCount.toLocaleString('en-IN')} 💎</span>`;
            } else {
                let subGemNote = subGems !== 0 ? ` <span style="font-size: 10px; color: ${subGems < 0 ? '#ef4444' : '#06b6d4'};">(${subGems > 0 ? '+' : ''}${subGems} 💎)</span>` : '';
                subValHtml = `<span class="coin-val coin-earn" style="font-size: 12px; font-weight: 700;">+${fmt(subCoins)} <span style="font-size: 10.5px; opacity: 0.8; font-weight: 500;">(${fmtCoins(subCoins)} c)</span>${subGemNote}</span>`;
            }

            return `
            <div style="display: flex; align-items: center; justify-content: space-between; padding: 7px 6px; border-bottom: 1px dashed #f1f5f9; background: #ffffff;">
                <div style="display: flex; flex-direction: column; gap: 2px;">
                    <span style="font-size: 11px; color: #475569; font-weight: 600; display: inline-flex; align-items: center; gap: 4px;">
                        🕒 ${formatLookupDate(sub.timestamp)}
                    </span>
                    ${sub.orderId ? `<span style="font-size: 10px; color: #94a3b8; font-family: monospace;">Ref: ${escapeHtml(sub.orderId)}</span>` : ''}
                </div>
                <div style="text-align: right;">
                    ${subValHtml}
                </div>
            </div>`;
        }).join('') : `<div style="padding: 8px 6px; font-size: 11px; color: #94a3b8;">No records found</div>`;

        return `
            <li class="all-earn-accordion-item" style="list-style: none; border-bottom: 1px solid #e2e8f0; margin-bottom: 6px; border-radius: 8px; overflow: hidden; background: #f8fafc;">
                <div class="all-earn-accordion-header" onclick="toggleUserLookupEarning(this)" style="display: flex; align-items: center; justify-content: space-between; padding: 10px 8px; cursor: pointer; user-select: none; transition: background 0.15s ease;">
                    <div style="display: flex; align-items: center; gap: 6px; flex: 1; min-width: 0;">
                        <span class="provider-name" style="font-size: 13px; font-weight: 700; color: #1e293b; overflow: hidden; text-overflow: ellipsis; white-space: nowrap;">
                            ${typeIcon}${escapeHtml(item.name)}
                        </span>
                        <span style="background: #e2e8f0; color: #475569; font-size: 10.5px; font-weight: 700; padding: 1px 6px; border-radius: 10px; flex-shrink: 0;">
                            ${subCount}
                        </span>
                    </div>
                    <div style="display: flex; align-items: center; gap: 8px; flex-shrink: 0;">
                        ${valDisplay}
                        <span class="all-earn-arrow" style="font-size: 10px; color: #64748b; font-weight: 700; margin-left: 2px;">▼</span>
                    </div>
                </div>
                <div class="all-earn-accordion-body" style="display: none; background: #ffffff; border-top: 1px solid #e2e8f0; padding: 4px 6px;">
                    ${subItemsHtml}
                </div>
            </li>`;
    }).join('') : '<li class="breakdown-item empty-row">No earnings found</li>';

    // Payouts History (Detailed date-wise with Success/Failed/Pending status)
    const rawPayoutList = Array.isArray(payoutHistory) ? payoutHistory : [];
    const sortedPayouts = [...rawPayoutList].sort((a, b) => new Date(b.timestamp || b.createdAt || 0) - new Date(a.timestamp || a.createdAt || 0));

    const isSuccessStatus = (s) => {
        const str = String(s || '').trim().toLowerCase();
        return str.includes('success') || str.includes('paid') || str.includes('completed') || str.includes('approved');
    };
    const isPendingStatus = (s) => {
        const str = String(s || '').trim().toLowerCase();
        return str.includes('pending') || str.includes('progress') || str.includes('process') || str.includes('queue') || str.includes('submit') || str.includes('created');
    };
    const isFailedStatus = (s) => {
        const str = String(s || '').trim().toLowerCase();
        return str.includes('fail') || str.includes('reject') || str.includes('cancel') || str.includes('decline');
    };

    const getStatusInfo = (status) => {
        if (isSuccessStatus(status)) {
            return {
                text: '✓ SUCCESS',
                color: '#16a34a',
                bg: '#dcfce7',
                border: '#86efac'
            };
        }
        if (isFailedStatus(status)) {
            return {
                text: '✕ FAILED',
                color: '#dc2626',
                bg: '#fee2e2',
                border: '#fca5a5'
            };
        }
        if (isPendingStatus(status)) {
            return {
                text: '⏳ PENDING',
                color: '#d97706',
                bg: '#fef3c7',
                border: '#fcd34d'
            };
        }
        return {
            text: String(status || 'UNKNOWN').toUpperCase(),
            color: '#64748b',
            bg: '#f1f5f9',
            border: '#cbd5e1'
        };
    };

    const formatPayoutDetails = (item) => {
        const details = item.methodDetails;
        const parts = [];
        if (item.txnId && item.txnId !== item.orderId) {
            parts.push(`Txn: ${item.txnId}`);
        }
        if (details) {
            if (typeof details === 'string' && details.trim()) {
                parts.push(details.trim());
            } else if (typeof details === 'object') {
                for (const [k, v] of Object.entries(details)) {
                    if (v && typeof v !== 'object') {
                        const label = k.replace(/([A-Z])/g, ' $1').replace(/^./, str => str.toUpperCase()).trim();
                        parts.push(`${label}: ${v}`);
                    }
                }
            }
        }
        if (item.redeemCode) {
            parts.push(`Code: ${item.redeemCode}`);
        }
        return parts.join(' • ');
    };

    const payList = sortedPayouts.length > 0 ? sortedPayouts.map((item) => {
        const statusInfo = getStatusInfo(item.status);
        const amount = Number(item.amount) || 0;
        const coins = Number(item.coins) || 0;
        const timeStr = formatLookupDate(item.timestamp || item.createdAt);
        const detailsStr = formatPayoutDetails(item);
        const reasonStr = item.message ? String(item.message).trim() : '';

        return `
        <li class="breakdown-item" style="padding: 10px 8px; display: flex; flex-direction: column; gap: 5px; border-bottom: 1px dashed #e2e8f0;">
            <div style="display: flex; align-items: center; justify-content: space-between; gap: 8px;">
                <div style="display: flex; align-items: center; gap: 7px; flex-wrap: wrap;">
                    <span class="provider-name" style="font-size: 13px; font-weight: 700; color: #1e293b;">
                        💸 ${escapeHtml(item.methodName || 'Payout')}
                    </span>
                    <span style="font-size: 10.5px; font-weight: 700; padding: 2px 7px; border-radius: 6px; background: ${statusInfo.bg}; color: ${statusInfo.color}; border: 1px solid ${statusInfo.border}; display: inline-flex; align-items: center;">
                        ${statusInfo.text}
                    </span>
                </div>
                <div style="text-align: right; flex-shrink: 0;">
                    <span class="coin-val" style="color: ${statusInfo.color}; font-weight: 800; font-size: 13.5px;">-₹${amount.toFixed(2)}</span>
                    <span style="font-size: 11px; opacity: 0.8; font-weight: 500; color: #64748b; margin-left: 3px;">(-${fmtCoins(coins)} c)</span>
                </div>
            </div>
            <div style="display: flex; align-items: center; justify-content: space-between; font-size: 11px; color: #64748b; flex-wrap: wrap; gap: 4px;">
                <span style="display: inline-flex; align-items: center; gap: 4px; font-weight: 500;">
                    🕒 ${timeStr}
                </span>
                ${item.orderId ? `<span style="font-family: monospace; font-size: 10.5px; color: #64748b; background: #f1f5f9; padding: 1px 6px; border-radius: 4px;">Ref: ${escapeHtml(item.orderId)}</span>` : ''}
            </div>
            ${detailsStr ? `<div style="font-size: 11px; color: #475569; background: #f8fafc; padding: 4px 8px; border-radius: 5px; border: 1px solid #f1f5f9;">${escapeHtml(detailsStr)}</div>` : ''}
            ${reasonStr ? `<div style="font-size: 11px; color: #dc2626; background: #fef2f2; padding: 4px 8px; border-radius: 5px; border: 1px solid #fee2e2; font-weight: 500;">⚠️ ${escapeHtml(reasonStr)}</div>` : ''}
        </li>`;
    }).join('') : '<li class="breakdown-item empty-row">No payouts found</li>';

    // Success & Pending Redeems metrics calculation
    const successfulPayouts = (Array.isArray(payoutHistory) ? payoutHistory : []).filter(p => isSuccessStatus(p.status));
    const pendingPayouts = (Array.isArray(payoutHistory) ? payoutHistory : []).filter(p => isPendingStatus(p.status));

    const pendingRedeemCount = Math.max(pendingPayouts.length, Number(user.totalPendingRedeemCount) || 0);
    const pendingRedeemAmount = pendingPayouts.length > 0 
        ? pendingPayouts.reduce((acc, p) => acc + (Number(p.amount) || 0), 0)
        : (Number(user.totalPendingRedeemAmount) || 0);
    const pendingRedeemCoins = pendingPayouts.length > 0
        ? pendingPayouts.reduce((acc, p) => acc + (Number(p.coins) || 0), 0)
        : (Number(user.totalPendingRedeemCoins) || 0);

    const successRedeemCount = Math.max(successfulPayouts.length, Number(user.totalSuccessRedeemCount) || 0);
    const successRedeemAmount = successfulPayouts.length > 0
        ? successfulPayouts.reduce((acc, p) => acc + (Number(p.amount) || 0), 0)
        : (Number(user.totalSuccessRedeemAmount) || 0);
    const successRedeemCoins = successfulPayouts.length > 0
        ? successfulPayouts.reduce((acc, p) => acc + (Number(p.coins) || 0), 0)
        : (Number(user.totalSuccessRedeemCoins) || 0);

    // Lifetime Coins & Distribution Calculations
    const totalLifetimeCoins = Math.max(Number(user.totalCoins) || 0, (Number(user.coins) || 0) + successRedeemCoins + pendingRedeemCoins);
    const totalBase = totalLifetimeCoins > 0 ? totalLifetimeCoins : 1;
    const successPct = Math.min(100, Math.round((successRedeemCoins / totalBase) * 100));
    const pendingPct = Math.min(100 - successPct, Math.round((pendingRedeemCoins / totalBase) * 100));
    const walletPct = Math.max(0, 100 - successPct - pendingPct);

    const joinedDateStr = formatLookupDate(user.createdAt || user.joinedDate || user.firstLogin);

    const html = `
        <div class="user-profile-shell">
            <div class="user-profile-header">
                <img src="${escapeHtml(safePhoto)}" class="user-avatar-placeholder" alt="Profile">
                <div class="user-identity">
                    <div class="user-name">${escapeHtml(user.userName || 'Unknown User')}</div>
                    <div class="user-email">${escapeHtml(user.email || 'No email')}</div>
                    <div class="user-meta">ID: ${escapeHtml(user.userId || 'N/A')} | Referral Code: ${escapeHtml(user.referralCode || 'N/A')} | Joined: ${escapeHtml(joinedDateStr)}</div>
                    <div class="user-state-row">
                        <span class="user-state-chip ${blocked ? 'warn' : 'ok'}">Account: ${blocked ? 'Blocked' : 'Active'}</span>
                        <span class="user-state-chip ${payoutBlocked ? 'danger' : 'ok'}">Payout: ${payoutBlocked ? 'Blocked' : 'Active'}</span>
                        <span class="user-state-chip ${accountDeleted ? 'danger' : 'ok'}">Account Deleted: ${accountDeleted ? 'True' : 'False'}</span>
                        <span class="user-state-chip ok" style="background:#ecfdf5; color:#047857; border-color:#a7f3d0; font-weight:700;">🎁 Success Redeem: ₹${Number(successRedeemAmount).toFixed(2)} (${successRedeemCount} Redeems)</span>
                        <span class="user-state-chip ${pendingRedeemCount > 0 ? 'warn' : 'ok'}" style="background:${pendingRedeemCount > 0 ? '#fffbeb' : '#f8fafc'}; color:${pendingRedeemCount > 0 ? '#b45309' : '#64748b'}; border-color:${pendingRedeemCount > 0 ? '#fde68a' : '#e2e8f0'}; font-weight:700;">⏳ Pending Payout: ₹${Number(pendingRedeemAmount).toFixed(2)} (${pendingRedeemCount} Pending / ${fmtCoins(pendingRedeemCoins)} c)</span>
                        <span class="user-state-chip ok" style="background:#e0f2fe; color:#0369a1; border-color:#bae6fd; font-weight:700;">Rate: 1 Rs = ${rate} Coins</span>
                    </div>
                    ${user.adminReason ? `<div class="user-admin-reason">Reason: ${escapeHtml(user.adminReason)}</div>` : ''}
                    ${payoutBlocked && payoutBlockReason ? `<div class="user-admin-reason" style="color:#ef4444; border-left-color:#ef4444;">Payout Block Reason: ${escapeHtml(payoutBlockReason)}</div>` : ''}
                </div>
            </div>


        <div class="stats-grid">

    <!-- 💼 Wallet -->
    <div class="stat-card">
        <div class="stat-label">Wallet Balance</div>
        <div class="stat-value stat-blue">${fmt(user.coins)} <span style="font-size: 13px; font-weight: 600; opacity: 0.85;">(${fmtCoins(user.coins)} Coins)</span></div>
    </div>

    <!-- 💎 Gems -->
    <div class="stat-card">
        <div class="stat-label">Gems Balance</div>
        <div class="stat-value" style="color: #06b6d4;">${(Number(user.gems) || 0).toLocaleString('en-IN')} <span style="font-size: 13px; font-weight: 600; opacity: 0.85;">💎 Gems</span></div>
    </div>

    <!-- 💰 Total Earned -->
    <div class="stat-card">
        <div class="stat-label">Total Earned</div>
        <div class="stat-value stat-green">${fmt(user.totalCoins)} <span style="font-size: 13px; font-weight: 600; opacity: 0.85;">(${fmtCoins(user.totalCoins)} Coins)</span></div>
    </div>

    <!-- 🎁 Total Success Redeem -->
    <div class="stat-card">
        <div class="stat-label">Total Success Redeem</div>
        <div class="stat-value" style="color: #059669;">₹${Number(successRedeemAmount).toFixed(2)} <span style="font-size: 13px; font-weight: 600; opacity: 0.85;">(${successRedeemCount} Redeems)</span></div>
    </div>

    <!-- ⏳ Pending Payout -->
    <div class="stat-card" style="border-left: 4px solid ${pendingRedeemCount > 0 ? '#f59e0b' : '#e2e8f0'};">
        <div class="stat-label">Pending Payout</div>
        <div class="stat-value" style="color: ${pendingRedeemCount > 0 ? '#d97706' : '#64748b'};">₹${Number(pendingRedeemAmount).toFixed(2)} <span style="font-size: 13px; font-weight: 600; opacity: 0.85;">(${pendingRedeemCount} Pending, ${fmtCoins(pendingRedeemCoins)} Coins)</span></div>
    </div>

</div>


<!-- ⭐ REFERRAL ANALYTICS -->
<div class="referral-analytics-card">

    <div class="ref-header">
        👥 Referral Analytics
    </div>

    <!-- 🔹 OVERVIEW -->
    <div class="ref-overview">

        <div class="ref-overview-item">
            <div class="ref-number">${referralStats.totalCount || 0}</div>
            <div class="ref-text">Total Referrals</div>
        </div>

        <div class="ref-overview-item">
            <div class="ref-number ref-green">
                ${fmt(referralStats.totalCoins || 0)}
            </div>
            <div class="ref-text">Total Earnings (${fmtCoins(referralStats.totalCoins || 0)} Coins)</div>
        </div>

    </div>

    <!-- 🔹 LEVEL BREAKDOWN -->
    <div class="ref-level-grid">

        <div class="ref-level">
            <div class="ref-level-title">L1</div>
            <div class="ref-level-users">${referralStats.level1Count || 0} users</div>
            <div class="ref-level-coins">${fmt(referralStats.level1Coins || 0)} <span style="font-size: 11px; opacity: 0.75;">(${fmtCoins(referralStats.level1Coins || 0)})</span></div>
        </div>

        <div class="ref-level">
            <div class="ref-level-title">L2</div>
            <div class="ref-level-users">${referralStats.level2Count || 0} users</div>
            <div class="ref-level-coins">${fmt(referralStats.level2Coins || 0)} <span style="font-size: 11px; opacity: 0.75;">(${fmtCoins(referralStats.level2Coins || 0)})</span></div>
        </div>

        <div class="ref-level">
            <div class="ref-level-title">L3</div>
            <div class="ref-level-users">${referralStats.level3Count || 0} users</div>
            <div class="ref-level-coins">${fmt(referralStats.level3Coins || 0)} <span style="font-size: 11px; opacity: 0.75;">(${fmtCoins(referralStats.level3Coins || 0)})</span></div>
        </div>

    </div>

</div>

            <div class="admin-tools-card">
                <div class="tools-hero">
                    <div>
                        <div class="tools-kicker">Admin Controls</div>
                        <div class="tools-title">User Actions</div>
                        <div class="tools-description">Manage bonus, deduction, block state, and account deletion controls.</div>
                    </div>
                    <div class="tools-indicator">Live</div>
                </div>

                <div class="tools-grid">
                    <div class="tool-panel panel-bonus">
                        <div class="tool-panel-head">
                            <h4>App Bonus</h4>
                            <span class="tool-tag">Coins Credit</span>
                        </div>
                        <p class="tool-note">Enter payout amount to credit bonus instantly.</p>
                        <div class="tool-inline">
                            <input id="app-bonus-payout" type="number" step="0.01" min="0" placeholder="e.g. ₹10" />
                            <button class="tool-btn" onclick="addAppBonusFromPopup()">Add Bonus</button>
                        </div>
                    </div>

                    <div class="tool-panel panel-deduct">
                        <div class="tool-panel-head">
                            <h4>Coins Deduct</h4>
                            <span class="tool-tag warn">Direct Deduct</span>
                        </div>
                       <p class="tool-note">Direct deduct (payout amount × ${rate} coins)</p>
                        <div style="display: flex; flex-direction: column; gap: 6px;">
                            <div class="tool-inline">
                                <input id="coins-deduct-payout" type="number" step="0.01" min="0" placeholder="e.g. ₹10" />
                                <button class="tool-btn warn" onclick="deductCoinsFromPopup()">Deduct Coins</button>
                            </div>
                            <input id="coins-deduct-reason" type="text" placeholder="Reason (e.g. Fake activity, Penalty)" style="padding: 6px 10px; font-size: 12px; border-radius: 6px; border: 1px solid #cbd5e1; outline: none; background: #ffffff;" />
                        </div>
                    </div>

                    <div class="tool-panel panel-block">
                        <div class="tool-panel-head">
                            <h4>Block Control</h4>
                            <span class="tool-tag danger">Security</span>
                        </div>
                        <p class="tool-note">Reason required when blocking an account.</p>
                        <input id="block-reason" type="text" placeholder="Reason for block (required for block)" />
                        <div class="tool-actions">
                            <button class="tool-btn danger" onclick="updateBlockFromPopup(true)">Block Account</button>
                            <button class="tool-btn success" onclick="updateBlockFromPopup(false)">Unblock Account</button>
                        </div>
                    </div>

                    <div class="tool-panel panel-payout-block">
                        <div class="tool-panel-head">
                            <h4>Withdraw Control</h4>
                            <span class="tool-tag danger">Payout Block</span>
                        </div>
                        <p class="tool-note">Reason required when blocking payouts.</p>
                        <input id="payout-block-reason" type="text" placeholder="Reason for payout block (required)" />
                        <div class="tool-actions">
                            <button class="tool-btn danger" onclick="updatePayoutBlockFromPopup(true)">Block Payout</button>
                            <button class="tool-btn success" onclick="updatePayoutBlockFromPopup(false)">Unblock Payout</button>
                        </div>
                    </div>

                    <div class="tool-panel panel-delete">
                        <div class="tool-panel-head">
                            <h4>Account Deleted</h4>
                            <span class="tool-tag warn">Flag Toggle</span>
                        </div>
                        <p class="tool-note">Reason required when setting account_deleted to true.</p>
                        <input id="account-deleted-reason" type="text" placeholder="Reason (required for true)" />
                        <div class="tool-actions">
                            <button class="tool-btn danger" onclick="toggleAccountDeletedFromPopup(true)">Set True</button>
                            <button class="tool-btn success" onclick="toggleAccountDeletedFromPopup(false)">Set False</button>
                        </div>
                        <div class="tool-actions single">
                            <button class="tool-btn danger" onclick="deleteAccountDocFromPopup()">Delete Full Account Doc</button>
                        </div>
                        <div class="tool-actions single" style="margin-top: 6px;">
                            <button class="tool-btn danger" style="background:#b91c1c; border-color:#991b1b; color:#fff;" onclick="wipeAllUserDataFromPopup()">Wipe All User Data (Hard Wipe)</button>
                        </div>
                    </div>
                </div>

                <div id="user-action-feedback" class="user-action-feedback"></div>
            </div>

            <div class="breakdown-section">
                <div class="breakdown-card">
                    <div class="breakdown-header earn-header">📅 Today's Earnings <span style="color:#16a34a;font-weight:600;">${fmt(todayTotal)} <span style="font-size: 12px; font-weight: 500;">(${fmtCoins(todayTotal)} Coins)</span></span>${todayGems !== 0 ? ` <span style="color:${todayGems < 0 ? '#ef4444' : '#06b6d4'}; font-size:12px; font-weight:700; margin-left:6px;">| ${todayGems < 0 ? '' : '+'}${todayGems.toLocaleString('en-IN')} 💎</span>` : ''}</div>
                    <ul class="breakdown-list" style="max-height: 420px; overflow-y: auto;">${todayEarningsList}</ul>
                </div>
                <div class="breakdown-card">
                    <div class="breakdown-header earn-header">🎁 All-Time Earnings</div>
                    <ul class="breakdown-list" style="max-height: 420px; overflow-y: auto;">${allEarnList}</ul>
                </div>
                <div class="breakdown-card">
                    <div class="breakdown-header payout-header" style="display: flex; align-items: center; justify-content: space-between;">
                        <span>💸 Payout History</span>
                        <span style="font-size: 11.5px; font-weight: 700; color: #64748b; background: #f1f5f9; padding: 2px 8px; border-radius: 12px;">${sortedPayouts.length} Records</span>
                    </div>
                    <ul class="breakdown-list" style="max-height: 420px; overflow-y: auto;">${payList}</ul>
                </div>
                <div class="breakdown-card" style="display: flex; flex-direction: column;">
                    <div class="breakdown-header" style="background: linear-gradient(135deg, #1e293b, #0f172a); color: #ffffff; display: flex; align-items: center; justify-content: space-between; padding: 10px 14px; font-weight: 700; font-size: 13.5px;">
                        <span>📊 Coins &amp; Redemption Breakdown</span>
                        <span style="font-size: 11px; font-weight: 600; opacity: 0.9; background: rgba(255,255,255,0.15); padding: 2px 8px; border-radius: 10px;">Total vs Redeemed</span>
                    </div>
                    <div style="padding: 14px; display: flex; flex-direction: column; gap: 12px; flex: 1; background: #ffffff;">
                        <!-- Distribution Visualizer -->
                        <div>
                            <div style="display: flex; justify-content: space-between; font-size: 11.5px; font-weight: 700; margin-bottom: 6px;">
                                <span style="color: #334155;">Earnings Distribution</span>
                                <span style="color: #0f172a;">${fmtCoins(totalLifetimeCoins)} Coins (${fmt(totalLifetimeCoins)})</span>
                            </div>
                            <div style="height: 10px; border-radius: 6px; background: #e2e8f0; display: flex; overflow: hidden;">
                                <div style="width: ${successPct}%; background: #10b981;" title="Redeemed: ${successPct}%"></div>
                                <div style="width: ${pendingPct}%; background: #f59e0b;" title="Pending: ${pendingPct}%"></div>
                                <div style="width: ${walletPct}%; background: #3b82f6;" title="Unredeemed / Wallet: ${walletPct}%"></div>
                            </div>
                            <div style="display: flex; gap: 10px; margin-top: 6px; font-size: 10.5px; flex-wrap: wrap;">
                                <span style="display: inline-flex; align-items: center; gap: 4px; color: #047857; font-weight: 600;"><span style="width: 8px; height: 8px; border-radius: 50%; background: #10b981;"></span> Redeemed (${successPct}%)</span>
                                <span style="display: inline-flex; align-items: center; gap: 4px; color: #b45309; font-weight: 600;"><span style="width: 8px; height: 8px; border-radius: 50%; background: #f59e0b;"></span> Pending (${pendingPct}%)</span>
                                <span style="display: inline-flex; align-items: center; gap: 4px; color: #1d4ed8; font-weight: 600;"><span style="width: 8px; height: 8px; border-radius: 50%; background: #3b82f6;"></span> Unredeemed (${walletPct}%)</span>
                            </div>
                        </div>

                        <!-- 4 Breakdown Rows -->
                        <div style="display: flex; flex-direction: column; gap: 8px;">
                            <!-- 1. Total Coins Earned -->
                            <div style="display: flex; justify-content: space-between; align-items: center; padding: 8px 10px; background: #f8fafc; border-radius: 8px; border: 1px solid #e2e8f0;">
                                <div style="display: flex; align-items: center; gap: 8px;">
                                    <span style="font-size: 16px;">💰</span>
                                    <div>
                                        <div style="font-weight: 700; color: #1e293b; font-size: 12.5px;">Total Coins Earned</div>
                                        <div style="font-size: 11px; color: #64748b;">Lifetime earnings from all sources</div>
                                    </div>
                                </div>
                                <div style="text-align: right;">
                                    <div style="font-weight: 800; color: #0f172a; font-size: 13px;">${fmtCoins(totalLifetimeCoins)} <span style="font-size: 10.5px; font-weight: 600; color: #64748b;">Coins</span></div>
                                    <div style="font-size: 11px; font-weight: 700; color: #16a34a;">${fmt(totalLifetimeCoins)}</div>
                                </div>
                            </div>

                            <!-- 2. Successfully Redeemed -->
                            <div style="display: flex; justify-content: space-between; align-items: center; padding: 8px 10px; background: #ecfdf5; border-radius: 8px; border: 1px solid #a7f3d0;">
                                <div style="display: flex; align-items: center; gap: 8px;">
                                    <span style="font-size: 16px;">✅</span>
                                    <div>
                                        <div style="font-weight: 700; color: #065f46; font-size: 12.5px;">Coins Redeemed (Paid)</div>
                                        <div style="font-size: 11px; color: #047857;">${successRedeemCount} Successful Payout(s)</div>
                                    </div>
                                </div>
                                <div style="text-align: right;">
                                    <div style="font-weight: 800; color: #047857; font-size: 13px;">${fmtCoins(successRedeemCoins)} <span style="font-size: 10.5px; font-weight: 600; color: #065f46;">Coins</span></div>
                                    <div style="font-size: 11px; font-weight: 700; color: #059669;">₹${Number(successRedeemAmount).toFixed(2)}</div>
                                </div>
                            </div>

                            <!-- 3. Pending Coins (Not Redeemed Yet) -->
                            <div style="display: flex; justify-content: space-between; align-items: center; padding: 8px 10px; background: #fffbeb; border-radius: 8px; border: 1px solid #fde68a;">
                                <div style="display: flex; align-items: center; gap: 8px;">
                                    <span style="font-size: 16px;">⏳</span>
                                    <div>
                                        <div style="font-weight: 700; color: #92400e; font-size: 12.5px;">Pending Coins (Not Redeemed Yet)</div>
                                        <div style="font-size: 11px; color: #b45309;">${pendingRedeemCount} Payout(s) pending approval</div>
                                    </div>
                                </div>
                                <div style="text-align: right;">
                                    <div style="font-weight: 800; color: #b45309; font-size: 13px;">${fmtCoins(pendingRedeemCoins)} <span style="font-size: 10.5px; font-weight: 600; color: #92400e;">Coins</span></div>
                                    <div style="font-size: 11px; font-weight: 700; color: #d97706;">₹${Number(pendingRedeemAmount).toFixed(2)}</div>
                                </div>
                            </div>

                            <!-- 4. Unredeemed Coins in Wallet -->
                            <div style="display: flex; justify-content: space-between; align-items: center; padding: 8px 10px; background: #eff6ff; border-radius: 8px; border: 1px solid #bfdbfe;">
                                <div style="display: flex; align-items: center; gap: 8px;">
                                    <span style="font-size: 16px;">💼</span>
                                    <div>
                                        <div style="font-weight: 700; color: #1e40af; font-size: 12.5px;">Unredeemed (In Wallet)</div>
                                        <div style="font-size: 11px; color: #2563eb;">Current Balance available to redeem</div>
                                    </div>
                                </div>
                                <div style="text-align: right;">
                                    <div style="font-weight: 800; color: #1d4ed8; font-size: 13px;">${fmtCoins(user.coins)} <span style="font-size: 10.5px; font-weight: 600; color: #1e40af;">Coins</span></div>
                                    <div style="font-size: 11px; font-weight: 700; color: #2563eb;">${fmt(user.coins)}</div>
                                </div>
                            </div>
                        </div>
                    </div>
                </div>
            </div>
        </div>
    `;

    const modalBody = document.getElementById('user-modal-body');
    modalBody.innerHTML = html;
}
