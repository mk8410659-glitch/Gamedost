// User Activity - Frontend Logic

let currentUserId = null;
let currentLookupType = 'userId';
let currentApp = '';
let currentUserData = null;
let referralLevelData = []; // Store referral data for level filtering

function escapeHtml(value) {
    return String(value || '')
        .replace(/&/g, '&amp;')
        .replace(/</g, '&lt;')
        .replace(/>/g, '&gt;')
        .replace(/"/g, '&quot;');
}

function formatCurrency(value) {
    return new Intl.NumberFormat('en-IN', {
        style: 'currency',
        currency: 'INR',
        minimumFractionDigits: 0,
        maximumFractionDigits: 2,
    }).format(Number(value) || 0);
}

function formatCoins(value) {
    return new Intl.NumberFormat('en-IN', {
        minimumFractionDigits: 0,
        maximumFractionDigits: 0,
    }).format(Number(value) || 0);
}

function getActiveConversionRate() {
    const rate = Number(currentUserData?.conversionRate || currentSuperOfferData?.conversionRate);
    return rate > 0 ? rate : 150;
}

function coinsToInr(coins, rate = getActiveConversionRate()) {
    const effRate = Number(rate) > 0 ? Number(rate) : 150;
    return formatCurrency((Number(coins) || 0) / effRate);
}

function formatCoinsWithInr(coins, rate = getActiveConversionRate()) {
    return `${formatCoins(coins)} Coins (${coinsToInr(coins, rate)})`;
}

function updateUaCoinEditPreview(inputEl) {
    if (!inputEl) return;
    const badge = inputEl.parentElement?.querySelector('.ua-coin-inr-preview');
    if (!badge) return;
    const val = Number(inputEl.value) || 0;
    badge.textContent = `≈ ${coinsToInr(val)}`;
}

function formatDate(value) {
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

function formatCooldownTime(ms) {
    if (!ms || ms <= 0) return '0s';
    const totalSec = Math.floor(ms / 1000);
    const hrs = Math.floor(totalSec / 3600);
    const mins = Math.floor((totalSec % 3600) / 60);
    const secs = totalSec % 60;
    if (hrs > 0) return `${hrs}h ${mins}m`;
    if (mins > 0) return `${mins}m ${secs}s`;
    return `${secs}s`;
}

function formatShortDate(value) {
    if (!value) return 'N/A';
    const date = new Date(value);
    if (Number.isNaN(date.getTime())) return 'N/A';
    return date.toLocaleDateString('en-IN', {
        timeZone: 'Asia/Kolkata',
        day: '2-digit',
        month: 'short',
        year: 'numeric',
    });
}

function formatIstForInput(rawDate) {
    if (!rawDate) return '';
    const date = new Date(rawDate);
    if (Number.isNaN(date.getTime())) return '';
    const istMs = date.getTime() + (5.5 * 60 * 60 * 1000);
    return new Date(istMs).toISOString().slice(0, 16);
}

function isToday(value) {
    if (!value) return false;
    const date = new Date(value);
    if (Number.isNaN(date.getTime())) return false;
    const now = new Date();
    return date.getDate() === now.getDate() &&
        date.getMonth() === now.getMonth() &&
        date.getFullYear() === now.getFullYear();
}

function getStatusClass(status) {
    const statusMap = {
        success: 'status-success',
        pending: 'status-pending',
        failed: 'status-failed',
        inprogress: 'status-inprogress',
    };
    return statusMap[status?.toLowerCase()] || 'status-pending';
}

function getStatusLabel(status) {
    const labelMap = {
        success: 'Success',
        pending: 'Pending',
        failed: 'Failed',
        inprogress: 'In Progress',
    };
    return labelMap[status?.toLowerCase()] || status || 'Unknown';
}

// User Details fields configuration
const USER_DETAILS_FIELDS = [
    { key: 'accountDeleted', label: 'Account Deleted', editable: true, type: 'boolean' },
    { key: 'blocked', label: 'Blocked', editable: true, type: 'boolean' },
    { key: 'coins', label: 'Coins', editable: true, type: 'number' },
    { key: 'gems', label: 'Gems', editable: true, type: 'number' },
    { key: 'country', label: 'Country', editable: true, type: 'text' },
    { key: 'deviceId', label: 'Device ID', editable: false, type: 'text' },
    { key: 'physicalDeviceId', label: 'Physical Device ID', editable: false, type: 'text' },
    { key: 'isRooted', label: 'Is Rooted', editable: false, type: 'boolean' },
    { key: 'isEmulator', label: 'Is Emulator', editable: false, type: 'boolean' },
    { key: 'isVpnActive', label: 'VPN Active', editable: false, type: 'boolean' },
    { key: 'isDeveloperOptions', label: 'Dev Options', editable: false, type: 'boolean' },
    { key: 'isMockLocation', label: 'Mock Location', editable: false, type: 'boolean' },
    { key: 'email', label: 'Email', editable: true, type: 'text' },
    { key: 'firstLogin', label: 'First Login', editable: false, type: 'datetime' },
    { key: 'gaid', label: 'GAID', editable: false, type: 'text' },
    { key: 'ipAddress', label: 'IP Address', editable: false, type: 'text' },
    { key: 'isGuest', label: 'Is Guest', editable: true, type: 'boolean' },
    { key: 'lastLogin', label: 'Last Login', editable: false, type: 'datetime' },
    { key: 'mobileNo', label: 'Mobile No', editable: true, type: 'text' },
    { key: 'name', label: 'Name', editable: true, type: 'text' },
    { key: 'photoUrl', label: 'Photo URL', editable: true, type: 'text' },
    { key: 'referralCode', label: 'Referral Code', editable: false, type: 'text' },
    { key: 'referredBy', label: 'Referred By (User ID or Direct Code)', editable: true, type: 'text' },
    { key: 'referred', label: 'Is Referred', editable: true, type: 'boolean' },
    { key: 'socialFollowed', label: 'Social Followed', editable: false, type: 'number' },
    { key: 'source', label: 'Source', editable: true, type: 'text' },
    { key: 'isGoogleAds', label: 'Google Ads User', editable: true, type: 'boolean' },
    { key: 'acquisitionSource', label: 'Acquisition Source', editable: true, type: 'text' },
    { key: 'appliedReferCode', label: 'Applied Refer Code', editable: true, type: 'text' },
    { key: 'installReferrer', label: 'Install Referrer Raw', editable: false, type: 'text' },
    { key: 'streak', label: 'Streak', editable: true, type: 'number' },
    { key: 'streakClaimed', label: 'Streak Claimed', editable: true, type: 'boolean' },
    { key: 'isSuperOfferUnlocked', label: 'Super Offer Unlocked (isOfferUnlocked)', editable: true, type: 'boolean' },
    { key: 'superOfferAssignType', label: 'Super Offer Assigned Mode', editable: true, type: 'text' },
    { key: 'superOfferGemsRequired', label: 'Current Super Offer Assigned Gems', editable: true, type: 'number' },
    { key: 'gameDailyLimit', label: 'Game Daily Limit', editable: true, type: 'number' },
    { key: 'gameClaimsToday', label: 'Game Claims Today', editable: true, type: 'number' },
    { key: 'superOfferLimit', label: 'Super Offer Unlock Limit', editable: true, type: 'number' },
    { key: 'superOfferGameInstallTriggerAt', label: 'Game Install Task Claim #', editable: true, type: 'number' },
    { key: 'superOfferClaimsToday', label: 'Super Offer Claims Today', editable: true, type: 'number' },
    { key: 'superOfferAssignedAt', label: 'Super Offer Assigned Date', editable: true, type: 'datetime' },
    { key: 'battleInstallTaskNumber', label: 'Battle Install Task Target Count', editable: true, type: 'number' },
    { key: 'battleInstallTaskCompletedToday', label: 'Battle Install Task Completed Today', editable: true, type: 'boolean' },
    { key: 'battleInstallTaskAssignedDate', label: 'Battle Install Task Assigned Date', editable: true, type: 'datetime' },
    { key: 'freeBattlesJoinedToday', label: 'Free Battles Joined Today', editable: true, type: 'number' },
    { key: 'battleDailyLimit', label: 'Battle Daily Limit', editable: true, type: 'number' },
    { key: 'totalCoins', label: 'Total Coins', editable: true, type: 'number' },
    { key: 'globalDailyMaxPayout', label: 'Global Daily Withdraw Limit', editable: false, type: 'number' },
    { key: 'todayWithdrawCount', label: 'Today Withdraw Count (IST)', editable: true, type: 'number' },
    { key: 'todayWithdrawRemaining', label: 'Today Withdraw Remaining', editable: false, type: 'number' },
    { key: 'todayWithdrawDateStr', label: 'Withdraw Limit Date (IST)', editable: false, type: 'text' },
    { key: 'todayTasksCount', label: 'Today Tasks / Rewards Count', editable: false, type: 'number' },
    { key: 'todayCoinsEarned', label: 'Today Coins Earned (IST)', editable: false, type: 'number' },
    { key: 'userId', label: 'User ID', editable: false, type: 'text' },
];

// Render user details table
function renderUserDetailsTable(userData) {
    const tbody = document.getElementById('ua-user-details-tbody');
    if (!tbody || !userData) return;

    tbody.innerHTML = USER_DETAILS_FIELDS.map(field => {
        let value = userData[field.key];
        if ((value === undefined || value === null || value === '') && field.key === 'name') {
            value = userData.displayName || userData.userName || '';
        }
        if ((value === undefined || value === null || value === '') && field.key === 'blocked') {
            value = userData.isBlocked ?? false;
        }
        const displayValue = formatFieldValue(value, field.type, field.key);

        if (field.editable) {
            return `
                <tr>
                    <td class="ua-detail-label">${field.label}</td>
                    <td class="ua-detail-value">
                        ${getEditInput(field, value)}
                    </td>
                </tr>`;
        } else {
            return `
                <tr>
                    <td class="ua-detail-label">${field.label}</td>
                    <td class="ua-detail-value">${displayValue}</td>
                </tr>`;
        }
    }).join('');
}

// Get edit input based on field type
function getEditInput(field, value) {
    switch (field.type) {
        case 'boolean':
            const boolStr = (value === true || value === 'true') ? 'true' : 'false';
            return `
                <select class="ua-edit-input" data-field="${field.key}" data-original="${boolStr}">
                    <option value="true" ${boolStr === 'true' ? 'selected' : ''}>True</option>
                    <option value="false" ${boolStr === 'false' ? 'selected' : ''}>False</option>
                </select>`;
        case 'number':
            const numVal = value ?? 0;
            if (field.key === 'coins' || field.key === 'totalCoins') {
                return `
                    <div style="display: inline-flex; align-items: center; gap: 10px; flex-wrap: wrap;">
                        <input type="number" class="ua-edit-input" data-field="${field.key}" data-original="${numVal}" value="${numVal}" oninput="updateUaCoinEditPreview(this)">
                        <span class="ua-coin-inr-preview" style="background: #f0fdf4; color: #15803d; border: 1px solid #bbf7d0; padding: 3px 10px; border-radius: 6px; font-size: 12px; font-weight: 800;">≈ ${coinsToInr(numVal)}</span>
                    </div>`;
            }
            return `<input type="number" class="ua-edit-input" data-field="${field.key}" data-original="${numVal}" value="${numVal}">`;
        case 'datetime':
            const dateVal = value ? new Date(value).toISOString().slice(0, 16) : '';
            return `<input type="datetime-local" class="ua-edit-input" data-field="${field.key}" data-original="${dateVal}" value="${dateVal}">`;
        default:
            const textVal = value ?? '';
            return `<input type="text" class="ua-edit-input" data-field="${field.key}" data-original="${textVal}" value="${textVal}">`;
    }
}

// Format field value for display
function formatFieldValue(value, type, key = '') {
    if (value === undefined || value === null || value === '') return '-';

    if (key === 'isRooted') {
        return value ? '<span style="color:#ef4444; font-weight:bold;">⚠️ Rooted</span>' : '<span style="color:#16a34a; font-weight:bold;">✅ Clean (Not Rooted)</span>';
    }
    if (key === 'isEmulator') {
        return value ? '<span style="color:#ea580c; font-weight:bold;">⚠️ Emulator</span>' : '<span style="color:#16a34a; font-weight:bold;">📱 Real Device</span>';
    }
    if (key === 'isVpnActive') {
        return value ? '<span style="color:#ef4444; font-weight:bold;">⚠️ VPN Active</span>' : '<span style="color:#16a34a; font-weight:bold;">✅ Direct IP</span>';
    }
    if (key === 'isDeveloperOptions') {
        return value ? '<span style="color:#ea580c; font-weight:bold;">⚠️ Enabled</span>' : '<span style="color:#16a34a; font-weight:bold;">✅ Disabled</span>';
    }
    if (key === 'isMockLocation') {
        return value ? '<span style="color:#ef4444; font-weight:bold;">⚠️ Mocked</span>' : '<span style="color:#16a34a; font-weight:bold;">✅ Real GPS</span>';
    }
    if (key === 'isGoogleAds') {
        return (value === true || value === 'true')
            ? '<span style="background:#dbeafe; color:#1d4ed8; padding:3px 8px; border-radius:6px; font-weight:800; border:1px solid #bfdbfe;">🎯 Google Ads</span>'
            : '<span style="color:#64748b; font-weight:600;">Organic / None</span>';
    }

    switch (type) {
        case 'boolean':
            return value ? 'True' : 'False';
        case 'number':
            return Number(value).toLocaleString('en-IN');
        case 'datetime':
            return formatDate(value);
        default:
            return escapeHtml(String(value));
    }
}

// Save user details
async function saveUserDetails() {
    currentApp = String(document.getElementById('appSelect')?.value || currentApp || '').trim();
    const effectiveUserId = currentUserData?.user?.userId || currentUserId;
    if (!currentApp || !effectiveUserId) {
        showAlert('No user selected');
        return;
    }

    const updates = {};
    const inputs = document.querySelectorAll('.ua-edit-input');

    inputs.forEach(input => {
        const field = input.dataset.field;
        if (!field) return;

        let value = input.value;
        const orig = input.dataset.original;

        // Skip fields that haven't been modified by admin (prevents stale balance overwrite)
        if (orig !== undefined && String(value).trim() === String(orig).trim()) {
            return;
        }

        const fieldConfig = USER_DETAILS_FIELDS.find(f => f.key === field);
        const type = fieldConfig ? fieldConfig.type : (input.type === 'number' ? 'number' : input.type === 'datetime-local' ? 'datetime' : 'text');

        if (fieldConfig && !fieldConfig.editable) return;

        if (type === 'boolean') {
            value = (value === 'true' || value === true);
        } else if (type === 'number') {
            value = value !== '' ? Number(value) : 0;
            if (isNaN(value)) value = 0;
        } else if (type === 'datetime') {
            if (value) {
                try {
                    const dateObj = new Date(value.includes('+') || value.includes('Z') ? value : value + ':00+05:30');
                    if (!isNaN(dateObj.getTime())) {
                        value = dateObj.toISOString();
                    } else {
                        value = null;
                    }
                } catch (e) {
                    value = null;
                }
            } else {
                value = null;
            }
        }

        updates[field] = value;
    });

    const redeemTaskProgress = {};
    document.querySelectorAll('.ua-redeem-preset-input').forEach(input => {
        const presetKey = input.dataset.presetKey;
        if (!presetKey) return;
        const orig = input.dataset.original;
        if (orig !== undefined && String(input.value).trim() === String(orig).trim()) {
            return;
        }
        const parsed = parseInt(input.value, 10);
        redeemTaskProgress[presetKey] = (!isNaN(parsed) && parsed >= 0) ? parsed : 0;
    });
    if (Object.keys(redeemTaskProgress).length > 0) {
        updates.redeemTaskProgress = redeemTaskProgress;
    }

    showLoading(true);

    try {
        const res = await fetch('/api/update-user-data', {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({
                app: currentApp,
                userId: effectiveUserId,
                updates
            })
        });

        const data = await res.json();

        if (data.success) {
            showAlert('User details saved successfully');
            if (currentUserData?.user?.userId) {
                openUserDetail(currentUserData.user.userId, 'userId');
            } else {
                openUserDetail(effectiveUserId, currentLookupType);
            }
        } else {
            showAlert('Error: ' + (data.message || 'Failed to save'));
        }
    } catch (err) {
        console.error('Error saving user details:', err);
        showAlert('Error saving user details: ' + (err.message || 'Server error'));
    } finally {
        showLoading(false);
    }
}

// Initialize page
async function initUserActivity() {
    currentApp = String(document.getElementById('appSelect')?.value || '').trim();
    if (!currentApp) return;

    if (typeof fetchUserDirectory === 'function') {
        fetchUserDirectory(true);
    }

    const urlParams = new URLSearchParams(window.location.search);
    const initialUserId = String(urlParams.get('userId') || urlParams.get('email') || '').trim();
    if (initialUserId) {
        openUserDetail(initialUserId, initialUserId.includes('@') ? 'email' : 'userId');
    }

    document.getElementById('appSelect')?.addEventListener('change', async () => {
        currentApp = String(document.getElementById('appSelect')?.value || '').trim();
        showListView();
        if (typeof fetchUserDirectory === 'function') {
            fetchUserDirectory(true);
        }
    });
}

function showListView() {
    document.getElementById('user-list-view').style.display = 'block';
    document.getElementById('user-detail-view').style.display = 'none';
    currentUserId = null;
    currentUserData = null;
    currentSuperOfferData = null;
}

function showDetailView() {
    document.getElementById('user-list-view').style.display = 'none';
    document.getElementById('user-detail-view').style.display = 'block';
}

function goBackToList() {
    showListView();
    if (typeof fetchUserDirectory === 'function') {
        fetchUserDirectory(false);
    }
}

function refreshUserDetail() {
    if (!currentUserId) {
        showAlert('No user selected');
        return;
    }
    openUserDetail(currentUserId, currentLookupType);
}

async function searchUserDirectly() {
    const searchInput = document.getElementById('ua-header-search-input');
    const input = String(searchInput?.value || '').trim();
    if (!input) {
        showAlert('Please enter a User ID, Email, or Referral Code');
        return;
    }

    // Reset date filters when searching a new user directly
    const sDate = document.getElementById('ua-start-date');
    const eDate = document.getElementById('ua-end-date');
    if (sDate) sDate.value = '';
    if (eDate) eDate.value = '';

    const lookupType = input.includes('@') ? 'email' : 'userId';
    await openUserDetail(input, lookupType);
}

async function openUserDetail(input, lookupType) {
    if (!input || !String(input).trim()) {
        showAlert('Invalid user');
        return;
    }

    const cleanInput = String(input).trim();
    currentUserId = cleanInput;
    currentLookupType = lookupType || (cleanInput.includes('@') ? 'email' : 'userId');
    currentApp = String(document.getElementById('appSelect')?.value || '').trim();

    // Immediately clear previous user cached data
    currentUserData = null;
    currentSuperOfferData = null;

    showLoading(true);
    showDetailView();

    // Clear previous user info from UI immediately so old data is not displayed
    const nameEl = document.getElementById('ua-user-name');
    const emailEl = document.getElementById('ua-user-email');
    const idEl = document.getElementById('ua-user-id');
    const refEl = document.getElementById('ua-referral-code');
    if (nameEl) nameEl.textContent = 'Loading...';
    if (emailEl) emailEl.textContent = 'Loading...';
    if (idEl) idEl.textContent = cleanInput;
    if (refEl) refEl.textContent = '-';

    const actList = document.getElementById('ua-activity-list');
    if (actList) actList.innerHTML = '<div class="ua-empty-state">Loading activity records...</div>';

    const tbodyPending = document.getElementById('ua-so-pending-tbody');
    const tbodyCompleted = document.getElementById('ua-so-completed-tbody');
    const tbodyRemoved = document.getElementById('ua-so-removed-tbody');
    const tbodyUninstalled = document.getElementById('ua-so-uninstalled-tbody');
    const tbodyTimeline = document.getElementById('ua-so-history-tbody');
    if (tbodyPending) tbodyPending.innerHTML = '<tr><td colspan="8" style="text-align: center; color: var(--muted); padding: 24px;">Loading pending offers...</td></tr>';
    if (tbodyCompleted) tbodyCompleted.innerHTML = '<tr><td colspan="8" style="text-align: center; color: var(--muted); padding: 24px;">Loading completed offers...</td></tr>';
    if (tbodyRemoved) tbodyRemoved.innerHTML = '<tr><td colspan="8" style="text-align: center; color: var(--muted); padding: 24px;">Loading removed offers...</td></tr>';
    if (tbodyUninstalled) tbodyUninstalled.innerHTML = '<tr><td colspan="8" style="text-align: center; color: var(--muted); padding: 24px;">Loading uninstalled apps...</td></tr>';
    if (tbodyTimeline) tbodyTimeline.innerHTML = '<tr><td colspan="9" style="text-align: center; color: var(--muted); padding: 24px;">Loading activity log...</td></tr>';

    try {
        const url = `/get-user-data?app=${encodeURIComponent(currentApp)}&${currentLookupType === 'email' ? 'email' : 'userId'}=${encodeURIComponent(cleanInput)}`;
        const res = await fetch(url, {
            headers: {
                'Accept': 'application/json',
                'X-Requested-With': 'XMLHttpRequest'
            }
        });

        let json = null;
        const contentType = String(res.headers.get('content-type') || '').toLowerCase();
        if (contentType.includes('application/json')) {
            json = await res.json();
        } else {
            const text = await res.text();
            throw new Error(res.status === 403 ? 'Access denied: missing permission' : (text || `HTTP error ${res.status}`));
        }

        if (!res.ok || !json.success) {
            throw new Error(json.message || 'User not found');
        }

        currentUserData = json;
        currentUserId = json.user?.userId || cleanInput;

        // Sync header search box with the loaded user ID
        const searchInput = document.getElementById('ua-header-search-input');
        if (searchInput) {
            searchInput.value = json.user?.userId || cleanInput;
        }

        renderUserDetail(json);

        // Always load Super Offer tab data for this new user so all tabs are fresh
        loadUserSuperOfferData();
    } catch (err) {
        console.error('Failed to load user data:', err);
        showAlert(err.message || 'Failed to load user data');
        showListView();
    } finally {
        showLoading(false);
    }
}

function renderUserDetail(data) {
    const {
        user = {},
        referralStats = {},
        payoutHistory = [],
        todayEarnings = {},
        allEarnings = [],
        dailyTaskHistory = [],
        taskHistory = [],
        gameHistory = [],
        rewardHistory = []
    } = data || {};
    const conversionRate = Number(data.conversionRate) > 0 ? Number(data.conversionRate) : 150;
    const fmt = (coins) => formatCurrency((Number(coins) || 0) / conversionRate);

    // Profile header
    document.getElementById('ua-user-avatar').src = user.photoUrl || 'https://via.placeholder.com/80?text=User';
    document.getElementById('ua-user-name').textContent = user.name || user.displayName || user.userName || 'User';
    document.getElementById('ua-user-email').textContent = user.email || 'No email';
    document.getElementById('ua-user-id').textContent = user.userId || '-';
    document.getElementById('ua-referral-code').textContent = user.referralCode || '-';

    // Status chips
    const statusChip = document.getElementById('ua-status-chip');
    if (user.blocked || user.isBlocked) {
        statusChip.textContent = 'Blocked';
        statusChip.className = 'ua-status-chip danger';
    } else {
        statusChip.textContent = 'Active';
        statusChip.className = 'ua-status-chip ok';
    }

    const deletedChip = document.getElementById('ua-deleted-chip');
    if (user.accountDeleted) {
        deletedChip.textContent = 'Account Deleted: True';
        deletedChip.className = 'ua-status-chip danger';
    } else {
        deletedChip.textContent = 'Account Deleted: False';
        deletedChip.className = 'ua-status-chip ok';
    }

    const rateChip = document.getElementById('ua-rate-chip');
    if (rateChip) {
        rateChip.textContent = `Rate: ₹1 = ${conversionRate} Coins`;
    }

    // Overview tab stats
    document.getElementById('ua-wallet-balance').innerHTML = `${formatCoins(user.coins)} Coins <span style="font-size: 0.72em; font-weight: 700; color: #16a34a;">(${fmt(user.coins)})</span>`;
    document.getElementById('ua-total-earned').innerHTML = `${formatCoins(user.totalCoins)} Coins <span style="font-size: 0.72em; font-weight: 700; color: #059669;">(${fmt(user.totalCoins)})</span>`;
    document.getElementById('ua-total-referrals').textContent = referralStats.totalCount || 0;

    // Profile info
    document.getElementById('ua-profile-name').textContent = user.name || user.displayName || user.userName || '-';
    document.getElementById('ua-profile-email').textContent = user.email || '-';
    document.getElementById('ua-profile-userid').textContent = user.userId || '-';
    document.getElementById('ua-profile-referral').textContent = user.referralCode || '-';
    const refByEl = document.getElementById('ua-profile-referred-by');
    if (refByEl) refByEl.textContent = user.referredBy || '-';

    // Daily Withdraw Limit & Today's Activity (IST)
    const ta = data.todayActivity || {};
    const limitVal = ta.globalDailyMaxPayout !== undefined ? Number(ta.globalDailyMaxPayout) : (Number(user.globalDailyMaxPayout) || 0);
    const usedToday = ta.todayWithdrawCount !== undefined ? Number(ta.todayWithdrawCount) : (Number(user.todayWithdrawCount) || 0);
    const remToday = Math.max(0, limitVal - usedToday);
    const wLimitEl = document.getElementById('ua-profile-withdraw-limit');
    if (wLimitEl) {
        wLimitEl.innerHTML = limitVal === 0
            ? '<span style="color:#dc2626;">0 / Day (Blocked)</span>'
            : `<span style="color:#052e1f;">${limitVal} / Day</span> <span style="font-size:11px; color:#64748b; font-weight:600;">(Global)</span>`;
    }
    const wTodayEl = document.getElementById('ua-profile-withdraw-today');
    if (wTodayEl) {
        const isMaxed = limitVal > 0 && usedToday >= limitVal;
        wTodayEl.innerHTML = `<span style="color:${isMaxed ? '#dc2626' : '#16a34a'};">${usedToday} / ${limitVal} Used</span> <span style="font-size:11px; color:#64748b; font-weight:600;">(${remToday} left • ${ta.dateStr || user.todayWithdrawDateStr || 'Today'})</span>`;
    }
    const todayActEl = document.getElementById('ua-profile-today-activity');
    if (todayActEl) {
        const tCount = ta.todayTasksCount !== undefined ? Number(ta.todayTasksCount) : (Number(user.todayTasksCount) || 0);
        const tCoins = ta.todayCoinsEarned !== undefined ? Number(ta.todayCoinsEarned) : (Number(user.todayCoinsEarned) || 0);
        const soToday = ta.superOfferClaimsToday !== undefined ? Number(ta.superOfferClaimsToday) : (Number(user.superOfferClaimsToday) || 0);
        todayActEl.textContent = `${tCount} Tasks/Rewards • ${formatCoins(tCoins)} Coins • ${soToday} Super Offers`;
    }

    // Render user details table
    renderUserDetailsTable(user);

    // ========== TASKS TAB ==========
    const assignTypeEl = document.getElementById('ua-task-assign-type');
    if (assignTypeEl) {
        assignTypeEl.value = user.superOfferAssignType === 'daily' ? 'daily' : 'hours';
    }
    // Game Play Limit & Progress
    const gameLimitEl = document.getElementById('ua-task-game-limit');
    if (gameLimitEl) {
        gameLimitEl.value = Number(user.gameDailyLimit) || 10;
    }
    const gameClaimsInputEl = document.getElementById('ua-game-claims-today-input');
    const gameTotalLimitSpan = document.getElementById('ua-game-total-limit');
    const gameClaimsTodayCalculated = Array.isArray(rewardHistory)
        ? rewardHistory.filter(r => {
            const p = String(r.provider || '').toLowerCase();
            return (p.includes('game gems') || p.includes('app install gems')) && isToday(r.timestamp);
        }).length
        : 0;
    const finalGameClaimsToday = user.gameClaimsToday !== undefined && user.gameClaimsToday !== null ? Number(user.gameClaimsToday) : gameClaimsTodayCalculated;

    if (gameClaimsInputEl) {
        gameClaimsInputEl.value = finalGameClaimsToday;
    }
    if (gameTotalLimitSpan) {
        gameTotalLimitSpan.textContent = Number(user.gameDailyLimit) || 10;
    }

    const gameTriggerEl = document.getElementById('ua-task-game-trigger');
    if (gameTriggerEl) {
        gameTriggerEl.value = user.superOfferGameInstallTriggerAt !== undefined && user.superOfferGameInstallTriggerAt !== null
            ? Number(user.superOfferGameInstallTriggerAt)
            : 2;
    }

    // Super Offer Unlock Limit & Progress
    const limitLabelEl = document.getElementById('ua-task-limit-label');
    const limitHelpEl = document.getElementById('ua-task-limit-help');
    const limitEl = document.getElementById('ua-task-limit');
    const totalLimitSpan = document.getElementById('ua-task-total-limit');
    const isHoursAssignType = (user.superOfferAssignType || 'hours') !== 'daily';

    function updateSuperOfferLimitDisplay(isHours) {
        const gapVal = user.superOfferGapMinutes !== undefined && user.superOfferGapMinutes !== null ? Number(user.superOfferGapMinutes) : 60;
        if (limitLabelEl) {
            limitLabelEl.textContent = isHours ? 'Super Offer Cooldown Gap (Minutes)' : 'Super Offer Unlock Limit (Daily Limit)';
        }
        if (limitHelpEl) {
            limitHelpEl.textContent = isHours
                ? 'Cooldown time in minutes required between Super Offer unlocks (e.g. 10 = 10 mins, 60 = 1 hr)'
                : 'Max times user can spend gems to unlock Super Offer per day';
        }
        if (limitEl) {
            limitEl.disabled = false;
            if (isHours) {
                limitEl.dataset.field = 'superOfferGapMinutes';
                limitEl.value = gapVal;
                limitEl.placeholder = 'e.g. 60';
            } else {
                limitEl.dataset.field = 'superOfferLimit';
                limitEl.value = Number(user.superOfferLimit) || 1;
                limitEl.placeholder = 'e.g. 10';
            }
        }
        if (totalLimitSpan) {
            if (isHours) {
                const hrs = Math.floor(gapVal / 60);
                const mins = gapVal % 60;
                const hrsText = hrs > 0 ? `${hrs}h${mins > 0 ? ` ${mins}m` : ''}` : `${mins}m`;
                totalLimitSpan.textContent = `${gapVal} Mins (${hrsText} Gap)`;
            } else {
                totalLimitSpan.textContent = Number(user.superOfferLimit) || 1;
            }
        }
    }

    updateSuperOfferLimitDisplay(isHoursAssignType);

    if (assignTypeEl) {
        assignTypeEl.onchange = function () {
            updateSuperOfferLimitDisplay(this.value !== 'daily');
        };
    }

    const claimsInputEl = document.getElementById('ua-task-claims-today-input');
    const finalSuperOfferClaimsToday = (user.superOfferClaimsToday !== undefined && user.superOfferClaimsToday !== null)
        ? Number(user.superOfferClaimsToday)
        : 0;

    if (claimsInputEl) {
        claimsInputEl.value = finalSuperOfferClaimsToday;
    }

    const gemsReqEl = document.getElementById('ua-task-super-offer-gems-required');
    if (gemsReqEl) {
        gemsReqEl.value = (user.superOfferGemsRequired !== undefined && user.superOfferGemsRequired !== null && user.superOfferGemsRequired !== '')
            ? Number(user.superOfferGemsRequired)
            : 0;
    }

    const assignedAtInputEl = document.getElementById('ua-task-assigned-at-input');
    if (assignedAtInputEl) {
        const rawDate = user.superOfferAssignedAt || user.updatedAt || user.lastActiveAt || user.createdAt;
        assignedAtInputEl.value = formatIstForInput(rawDate);
    }

    const isUnlockedEl = document.getElementById('ua-task-is-unlocked');
    const methodBadgeEl = document.getElementById('ua-task-unlocked-method-badge');
    if (isUnlockedEl) {
        const isUnlocked = user.isSuperOfferUnlocked === true;
        isUnlockedEl.value = isUnlocked ? 'true' : 'false';
        if (methodBadgeEl) {
            const unlockedMethod = user.superOfferUnlockedMethod || user.superOfferActiveSnapshot?.activeMethod;
            if (isUnlocked && unlockedMethod) {
                methodBadgeEl.innerHTML = getSoMethodBadge(unlockedMethod);
                methodBadgeEl.style.display = 'inline-block';
            } else {
                methodBadgeEl.innerHTML = '';
                methodBadgeEl.style.display = 'none';
            }
        }
    }

    const gameAssignedAtInputEl = document.getElementById('ua-task-game-assigned-at-input');
    if (gameAssignedAtInputEl) {
        const rawDate = user.gameAssignedAt || user.createdAt;
        gameAssignedAtInputEl.value = formatIstForInput(rawDate);
    }

    // Populate Battle Install Task inputs
    const battleLimitEl = document.getElementById('ua-task-battle-limit');
    if (battleLimitEl) {
        battleLimitEl.value = Number(user.battleInstallTaskNumber) || 0;
    }
    const battleCompletedTodayEl = document.getElementById('ua-task-battle-completed-today');
    if (battleCompletedTodayEl) {
        battleCompletedTodayEl.value = user.battleInstallTaskCompletedToday ? 'true' : 'false';
    }
    const battleTotalLimitEl = document.getElementById('ua-task-battle-total-limit');
    if (battleTotalLimitEl) {
        battleTotalLimitEl.textContent = Number(user.battleInstallTaskNumber) || 0;
    }
    const battleAssignedAtEl = document.getElementById('ua-task-battle-assigned-at-input');
    if (battleAssignedAtEl) {
        const rawDate = user.battleInstallTaskAssignedDate || user.createdAt;
        battleAssignedAtEl.value = formatIstForInput(rawDate);
    }
    const freeJoinedCountEl = document.getElementById('ua-task-free-joined-count');
    if (freeJoinedCountEl) {
        freeJoinedCountEl.value = Number(user.freeBattlesJoinedToday) || 0;
    }
    const battleDailyLimitEl = document.getElementById('ua-task-battle-daily-limit');
    if (battleDailyLimitEl) {
        battleDailyLimitEl.value = Number(user.battleDailyLimit) || 0;
    }

    const superOfferAssignedTodayEl = document.getElementById('ua-task-super-offer-assigned-today');
    if (superOfferAssignedTodayEl) {
        const todayStr = new Date().toLocaleDateString('en-CA', { timeZone: 'Asia/Kolkata' });
        const isAssigned = (user.superOfferAssignedDateStr === todayStr);
        superOfferAssignedTodayEl.value = isAssigned ? 'true' : 'false';
    }

    const gameAssignedTodayEl = document.getElementById('ua-task-game-assigned-today');
    if (gameAssignedTodayEl) {
        const todayStr = new Date().toLocaleDateString('en-CA', { timeZone: 'Asia/Kolkata' });
        const isAssigned = (user.gameAssignedDateStr === todayStr);
        gameAssignedTodayEl.value = isAssigned ? 'true' : 'false';
    }

    // Sync dataset.original on all Tasks tab inputs so unmodified fields never overwrite Overview edits
    document.querySelectorAll('#ua-tab-tasks .ua-edit-input').forEach(el => {
        el.dataset.original = String(el.value ?? '').trim();
    });

    // Render Daily Challenge Progress
    renderDailyChallengeTasks(data.dailyChallenge);

    // Render Redeem Check & App Task Presets (Today IST)
    renderRedeemCheckPresets(data.redeemCheckStatus);

    // ========== EARNINGS TAB ==========
    // 1. Redeem & Pending Coins Summary Cards
    const successfulPayouts = (payoutHistory || []).filter(p => ['success', 'successful', 'paid', 'completed'].includes(String(p.status || '').toLowerCase()));
    const pendingPayouts = (payoutHistory || []).filter(p => ['pending', 'processing', 'in_progress'].includes(String(p.status || '').toLowerCase()));

    const totalRedeemCoins = successfulPayouts.reduce((sum, p) => sum + (Number(p.coins) || ((Number(p.amount) || 0) * conversionRate)), 0);
    const totalRedeemAmount = successfulPayouts.reduce((sum, p) => sum + (Number(p.amount) || 0), 0);

    const pendingRedeemCoins = pendingPayouts.reduce((sum, p) => sum + (Number(p.coins) || ((Number(p.amount) || 0) * conversionRate)), 0);
    const pendingRedeemAmount = pendingPayouts.reduce((sum, p) => sum + (Number(p.amount) || 0), 0);

    const userCurrentCoins = Number(user.coins) || 0;
    const userCurrentInRs = (userCurrentCoins / conversionRate);

    const elTotalRedeemCoins = document.getElementById('ua-earnings-total-redeem-coins');
    if (elTotalRedeemCoins) elTotalRedeemCoins.textContent = `${totalRedeemCoins.toLocaleString('en-IN')} Coins`;

    const elTotalRedeemAmount = document.getElementById('ua-earnings-total-redeem-amount');
    if (elTotalRedeemAmount) elTotalRedeemAmount.textContent = `≈ ${formatCurrency(totalRedeemAmount)} (Completed)`;

    const elPendingRedeemCoins = document.getElementById('ua-earnings-pending-redeem-coins');
    if (elPendingRedeemCoins) elPendingRedeemCoins.textContent = `${pendingRedeemCoins.toLocaleString('en-IN')} Coins`;

    const elPendingRedeemAmount = document.getElementById('ua-earnings-pending-redeem-amount');
    if (elPendingRedeemAmount) elPendingRedeemAmount.textContent = `In Process: ${formatCurrency(pendingRedeemAmount)}`;

    const elRemainingCoins = document.getElementById('ua-earnings-remaining-wallet-coins');
    if (elRemainingCoins) elRemainingCoins.textContent = `Available Balance: ${userCurrentCoins.toLocaleString('en-IN')} Coins (${formatCurrency(userCurrentInRs)})`;

    // 2. Today's Earnings
    const todayTotal = todayEarnings.totalCoins || 0;
    document.getElementById('ua-today-total').innerHTML = `${formatCoins(todayTotal)} Coins <span style="font-size: 0.72em; font-weight: 700; color: #16a34a;">(${fmt(todayTotal)})</span>`;

    const todayItems = todayEarnings.items || [];
    const todayEarningsList = document.getElementById('ua-today-earnings-list');
    if (todayItems.length > 0) {
        todayEarningsList.innerHTML = todayItems.map(item => {
            const label = item.provider || item.taskId || item.gameId || item.type || 'Unknown';
            const gemVal = Number(item.gems) || 0;
            const coinVal = Number(item.coins) || 0;
            const isGem = item.rewardType === 'gem' || (gemVal !== 0 && coinVal === 0) || (label && label.toLowerCase().includes('gem'));
            const num = isGem ? (gemVal || coinVal) : coinVal;
            const sign = num > 0 ? '+' : num < 0 ? '-' : '';
            const isNegative = num < 0;
            const displayVal = isGem
                ? `${sign}${Math.abs(num)} Gems 💎`
                : `${sign}${formatCoins(Math.abs(num))} Coins (${isNegative ? '-' : ''}${fmt(Math.abs(num))})`;
            const valColor = isNegative 
                ? '#dc2626' 
                : isGem 
                    ? '#8b5cf6' 
                    : '#16a34a';

            const icon = isGem
                ? '<i class="fa-solid fa-gem" style="color: #8b5cf6;"></i>'
                : item.type === 'reward' ? '<i class="fa-solid fa-bullseye" style="color: #6366f1;"></i>'
                : item.type === 'daily_task' ? '<i class="fa-solid fa-calendar-check" style="color: #06b6d4;"></i>'
                : item.type === 'task' ? '<i class="fa-solid fa-circle-check" style="color: #10b981;"></i>'
                : item.type === 'game' ? '<i class="fa-solid fa-gamepad" style="color: #8b5cf6;"></i>'
                : '<i class="fa-solid fa-coins" style="color: #d97706;"></i>';

            return `
                <div class="ua-breakdown-item">
                    <div>
                        <span class="ua-breakdown-label">${icon} ${escapeHtml(label)}</span>
                        <span class="ua-breakdown-time">${formatDate(item.timestamp)}</span>
                    </div>
                    <span class="ua-breakdown-value" style="color: ${valColor}; font-weight: 700;">${displayVal}</span>
                </div>`;
        }).join('');
    } else {
        todayEarningsList.innerHTML = '<div class="ua-empty-state">No earnings today</div>';
    }

    // All-time earnings - EXPANDABLE with date-wise breakdown
    const allTimeTotal = allEarnings
        .filter(e => e.rewardType !== 'gem' && (!e.name || !e.name.toLowerCase().includes('gem')))
        .reduce((sum, e) => sum + (Number(e.coins) || 0), 0);
    document.getElementById('ua-alltime-total').innerHTML = `${formatCoins(allTimeTotal)} Coins <span style="font-size: 0.72em; font-weight: 700; color: #16a34a;">(${fmt(allTimeTotal)})</span>`;

    // Build date-wise data for each earnings source
    const allEarningsList = document.getElementById('ua-alltime-earnings-list');
    if (allEarnings.length > 0) {
        // Get all history data grouped by source
        const sourceHistory = {};

        rewardHistory.forEach(r => {
            const key = r.provider || 'Reward';
            const gemVal = Number(r.gems) || 0;
            const coinVal = Number(r.coins) || 0;
            const isGem = r.rewardType === 'gem' || (gemVal !== 0 && coinVal === 0) || key.toLowerCase().includes('gem');
            if (!sourceHistory[key]) sourceHistory[key] = { items: [], total: 0, isGem: isGem };
            const amount = isGem ? (gemVal || coinVal) : coinVal;
            sourceHistory[key].items.push({ coins: amount, isGem: isGem, timestamp: r.timestamp });
            sourceHistory[key].total += amount;
        });

        dailyTaskHistory.forEach(t => {
            const key = t.taskId || 'Daily Task';
            if (!sourceHistory[key]) sourceHistory[key] = { items: [], total: 0, isGem: false };
            sourceHistory[key].items.push({ coins: t.coins, isGem: false, timestamp: t.timestamp });
            sourceHistory[key].total += Number(t.coins) || 0;
        });

        taskHistory.forEach(t => {
            const key = t.taskId || 'Task';
            if (!sourceHistory[key]) sourceHistory[key] = { items: [], total: 0, isGem: false };
            sourceHistory[key].items.push({ coins: t.coins, isGem: false, timestamp: t.timestamp });
            sourceHistory[key].total += Number(t.coins) || 0;
        });

        gameHistory.forEach(g => {
            const key = g.gameId || 'Game';
            if (!sourceHistory[key]) sourceHistory[key] = { items: [], total: 0, isGem: false };
            sourceHistory[key].items.push({ coins: g.coins, isGem: false, timestamp: g.timestamp });
            sourceHistory[key].total += Number(g.coins) || 0;
        });

        allEarningsList.innerHTML = Object.entries(sourceHistory).map(([source, data]) => {
            const isGem = data.isGem || source.toLowerCase().includes('gem');
            const formatSignedNumber = (val) => {
                const num = Number(val) || 0;
                const sign = num > 0 ? '+' : num < 0 ? '-' : '';
                return {
                    text: isGem
                        ? `${sign}${Math.abs(num)} Gems 💎`
                        : `${sign}${formatCoins(Math.abs(num))} Coins (${num < 0 ? '-' : ''}${fmt(Math.abs(num))})`,
                    color: num < 0 ? '#dc2626' : isGem ? '#8b5cf6' : '#16a34a'
                };
            };

            const itemsHtml = data.items.map(item => {
                const formatted = formatSignedNumber(item.coins);
                return `
                    <div class="ua-expand-item">
                        <span class="ua-expand-date">${formatDate(item.timestamp)}</span>
                        <span class="ua-expand-coins" style="color: ${formatted.color}; font-weight: 700;">${formatted.text}</span>
                    </div>
                `;
            }).join('');

            const totalFormatted = formatSignedNumber(data.total);

            return `
                <div class="ua-expandable-item">
                    <div class="ua-expandable-header" onclick="toggleEarningsExpand(this)">
                        <span class="ua-breakdown-label">${isGem ? '💎 ' : ''}${escapeHtml(source)}</span>
                        <div>
                            <span class="ua-breakdown-value" style="color: ${totalFormatted.color}; font-weight: 700;">${totalFormatted.text}</span>
                            <span class="ua-expand-arrow">▼</span>
                        </div>
                    </div>
                    <div class="ua-expandable-content" style="display: none;">
                        ${itemsHtml}
                    </div>
                </div>`;
        }).join('');
    } else {
        allEarningsList.innerHTML = '<div class="ua-empty-state">No earnings found</div>';
    }

    // ========== REFERRALS TAB ==========
    const refTotalCoins = referralStats.totalCoins || 0;
    const refL1Coins = referralStats.level1Coins || 0;
    const refL2Coins = referralStats.level2Coins || 0;
    const refL3Coins = referralStats.level3Coins || 0;
    document.getElementById('ua-ref-total').textContent = referralStats.totalCount || 0;
    document.getElementById('ua-ref-earnings').innerHTML = `${formatCoins(refTotalCoins)} Coins <span style="font-size: 0.72em; font-weight: 700; color: #059669;">(${fmt(refTotalCoins)})</span>`;

    // Make level cards clickable
    const l1Card = document.getElementById('ua-ref-l1-users').parentElement;
    const l2Card = document.getElementById('ua-ref-l2-users').parentElement;
    const l3Card = document.getElementById('ua-ref-l3-users').parentElement;

    l1Card.style.cursor = 'pointer';
    l1Card.onclick = () => showReferralLevel(1);
    l2Card.style.cursor = 'pointer';
    l2Card.onclick = () => showReferralLevel(2);
    l3Card.style.cursor = 'pointer';
    l3Card.onclick = () => showReferralLevel(3);

    document.getElementById('ua-ref-l1-users').textContent = `${referralStats.level1Count || 0} users`;
    document.getElementById('ua-ref-l1-coins').textContent = `${formatCoins(refL1Coins)} Coins (${fmt(refL1Coins)})`;
    document.getElementById('ua-ref-l2-users').textContent = `${referralStats.level2Count || 0} users`;
    document.getElementById('ua-ref-l2-coins').textContent = `${formatCoins(refL2Coins)} Coins (${fmt(refL2Coins)})`;
    document.getElementById('ua-ref-l3-users').textContent = `${referralStats.level3Count || 0} users`;
    document.getElementById('ua-ref-l3-coins').textContent = `${formatCoins(refL3Coins)} Coins (${fmt(refL3Coins)})`;

    // ========== PAYOUTS TAB ==========
    // Calculate success stats
    const successPayouts = payoutHistory.filter(p => p.status?.toLowerCase() === 'success');
    const totalSuccessAmount = successPayouts.reduce((sum, p) => sum + (Number(p.amount) || 0), 0);
    const totalSuccessCoins = successPayouts.reduce((sum, p) => sum + (Number(p.coins) || 0), 0);

    // Add payout stats
    const payoutStatsHtml = `
        <div class="ua-payout-stats">
            <div class="ua-payout-stat">
                <span class="ua-payout-stat-label">Total Payouts</span>
                <span class="ua-payout-stat-value">${payoutHistory.length}</span>
            </div>
            <div class="ua-payout-stat">
                <span class="ua-payout-stat-label">Successful</span>
                <span class="ua-payout-stat-value stat-green">${successPayouts.length}</span>
            </div>
            <div class="ua-payout-stat">
                <span class="ua-payout-stat-label">Total Withdrawn</span>
                <span class="ua-payout-stat-value stat-green">${formatCurrency(totalSuccessAmount)} <span style="font-size: 12px; font-weight: 700; color: #64748b;">(${formatCoins(totalSuccessCoins)} Coins)</span></span>
            </div>
            <div class="ua-payout-stat">
                <span class="ua-payout-stat-label">Pending/Failed</span>
                <span class="ua-payout-stat-value">${payoutHistory.length - successPayouts.length}</span>
            </div>
        </div>
    `;

    const payoutsList = document.getElementById('ua-payouts-list');
    if (payoutHistory.length > 0) {
        payoutsList.innerHTML = payoutStatsHtml + `
            <table class="ua-table">
                <thead>
                    <tr>
                        <th>Date & Time</th>
                        <th>Method</th>
                        <th>Amount</th>
                        <th>Coins</th>
                        <th>Status</th>
                    </tr>
                </thead>
                <tbody>
                    ${payoutHistory.map(p => `
                        <tr>
                            <td>${formatDate(p.timestamp)}</td>
                            <td>${escapeHtml(p.methodName)}</td>
                            <td>${formatCurrency(p.amount)}</td>
                            <td>${(Number(p.coins) || 0).toLocaleString('en-IN')} Coins <span style="font-size: 11.5px; color: #64748b; font-weight: 600;">(${fmt(p.coins || 0)})</span></td>
                            <td><span class="status-badge ${getStatusClass(p.status)}">${getStatusLabel(p.status)}</span></td>
                        </tr>
                    `).join('')}
                </tbody>
            </table>`;
    } else {
        payoutsList.innerHTML = payoutStatsHtml + '<div class="ua-empty-state">No payout records</div>';
    }

    // ========== ACTIVITY LOG TAB ==========
    const activityItems = [];

    (rewardHistory || []).forEach(r => {
        const coins = Number(r.coins) || 0;
        const gems = Number(r.gems) || 0;

        // Skip Super Offer coin entries from rewardHistory only if superOfferHistory already has detailed entries (never skip API integration callbacks)
        const prov = String(r.provider || '');
        const isApiIntegrationEntry = Boolean(r.isApiIntegration) || /^CBK_|^txn_credit_/i.test(String(r.orderId || ''));
        const isGemEntry = (r.rewardType === 'gem' || gems !== 0 || prov.toLowerCase().includes('gem'));
        const isDeductEntry = (r.provider === 'Super Offer Rejected' || coins < 0);
        const isSuperOfferCoinEntry = !isApiIntegrationEntry && !isGemEntry && !isDeductEntry && (prov.startsWith('Super Offer') || prov.startsWith('Mega Offer')) &&
            r.provider !== 'Super Offer Unlock';

        if (isSuperOfferCoinEntry && (data.superOfferHistory || []).length > 0) {
            return;
        }

        activityItems.push({
            type: isGemEntry ? 'gem' : (isDeductEntry ? 'deduction' : (gems !== 0 && coins === 0 ? 'gem' : 'reward')),
            label: r.provider || (isGemEntry ? 'Gem Refund' : 'Reward'),
            coins: coins,
            gems: gems,
            rewardType: r.rewardType,
            timestamp: r.timestamp || r.createdAt,
        });
    });

    (dailyTaskHistory || []).forEach(t => {
        activityItems.push({
            type: 'daily_task',
            label: t.taskId || 'Daily Task',
            coins: Number(t.coins) || 0,
            timestamp: t.timestamp || t.createdAt,
        });
    });

    (taskHistory || []).forEach(t => {
        activityItems.push({
            type: 'task',
            label: t.taskId || 'Task',
            coins: Number(t.coins) || 0,
            timestamp: t.timestamp || t.createdAt,
        });
    });

    (gameHistory || []).forEach(g => {
        activityItems.push({
            type: 'game',
            label: g.gameId || 'Game',
            coins: Number(g.coins) || 0,
            timestamp: g.timestamp || g.createdAt,
        });
    });

    (payoutHistory || []).forEach(p => {
        const pCoins = Number(p.coins) || 0;
        const pAmt = Number(p.amount) || 0;
        activityItems.push({
            type: 'payout',
            label: `${p.methodName || 'Withdrawal'} Withdrawal`,
            coins: -(pCoins || Math.round(pAmt * conversionRate)),
            payoutAmount: pAmt,
            coinsUsed: p.coins,
            timestamp: p.timestamp || p.createdAt,
            status: p.status,
        });
    });

    (data.superOfferHistory || []).forEach(so => {
        const isUninstalledMarker = (so.stepType === 'uninstalled' || so.stepType === 'removed' || so.stepName === 'App Uninstalled' || so.stepName === 'Offer Removed') &&
            (!so.coins || Number(so.coins) === 0);
        if (isUninstalledMarker) {
            return;
        }

        const m = Number(so.activeMethod || so.method) || (so.stepType === 'screenshot' || so.proofImageUrl ? 4 : (so.stepType === 'usage' ? 3 : (so.stepType === 'ad' ? 1 : 2)));
        const isCompletedStep = so.status === 'completed' || so.status === 'approved' || so.status === 'success';
        const isMethod1Ad = (m === 1 || so.stepType === 'ad');
        const appTitle = isMethod1Ad ? (so.appName || 'Watch Video Ad') : (so.appName || so.packageName || 'App');
        const stepTitle = isMethod1Ad ? 'Watch Ad' : (so.stepName || 'Step ' + (so.stepNumber || 1));
        activityItems.push({
            type: 'super_offer',
            label: `Super Offer [Method ${m}]: ${appTitle} (${stepTitle})`,
            coins: Number(so.coins) || 0,
            timestamp: so.createdAt || so.installedAt || so.timestamp,
            status: isCompletedStep ? '' : so.status,
        });
    });

    // Sort by timestamp descending
    activityItems.sort((a, b) => {
        const timeA = a.timestamp ? new Date(a.timestamp).getTime() : 0;
        const timeB = b.timestamp ? new Date(b.timestamp).getTime() : 0;
        return timeB - timeA;
    });

    const activityList = document.getElementById('ua-activity-list');
    if (activityItems.length > 0) {
        activityList.innerHTML = activityItems.map(item => {
            const isGem = item.type === 'gem' || (item.gems && item.gems !== 0 && (!item.coins || item.coins === 0));
            const isDeduct = item.type === 'deduction' || item.coins < 0;
            const icon = isGem
                ? '<i class="fa-solid fa-gem" style="color: #a855f7;"></i>'
                : isDeduct ? '<i class="fa-solid fa-circle-minus" style="color: #dc2626;"></i>'
                : item.type === 'reward' ? '<i class="fa-solid fa-bullseye" style="color: #6366f1;"></i>'
                : item.type === 'super_offer' ? '<i class="fa-solid fa-bolt" style="color: #f59e0b;"></i>'
                : item.type === 'daily_task' ? '<i class="fa-solid fa-calendar-check" style="color: #06b6d4;"></i>'
                : item.type === 'task' ? '<i class="fa-solid fa-circle-check" style="color: #10b981;"></i>'
                : item.type === 'game' ? '<i class="fa-solid fa-gamepad" style="color: #8b5cf6;"></i>'
                : item.type === 'payout' ? '<i class="fa-solid fa-money-bill-transfer" style="color: #dc2626;"></i>'
                : '<i class="fa-solid fa-coins" style="color: #d97706;"></i>';

            let valueHtml = '';
            if (isGem) {
                const gemVal = item.gems || 0;
                const valueClass = gemVal >= 0 ? 'coin-earn' : 'coin-spend';
                valueHtml = `<div class="ua-activity-coins ${valueClass}" style="color: ${gemVal >= 0 ? '#9333ea' : '#dc2626'} !important; font-weight: 700;">${gemVal >= 0 ? '+' : ''}${gemVal} Gems 💎</div>`;
            } else if (item.type === 'payout') {
                const absCoins = Math.abs(Number(item.coins) || 0);
                const inrStr = item.payoutAmount > 0 ? formatCurrency(item.payoutAmount) : fmt(absCoins);
                valueHtml = `<div class="ua-activity-coins coin-spend" style="color: #dc2626 !important; font-weight: 700;">-${formatCoins(absCoins)} Coins (-${inrStr})</div>`;
            } else {
                const valueClass = item.coins >= 0 ? 'coin-earn' : 'coin-spend';
                const absCoins = Math.abs(Number(item.coins) || 0);
                const sign = item.coins >= 0 ? '+' : '-';
                const coinsText = `${sign}${formatCoins(absCoins)} Coins (${item.coins < 0 ? '-' : ''}${fmt(absCoins)})`;
                valueHtml = `<div class="ua-activity-coins ${valueClass}" style="${item.coins < 0 ? 'color: #dc2626 !important; font-weight: 700;' : ''}">${coinsText}</div>`;
            }

            const showStatus = item.status && (item.type === 'payout' || (!['completed', 'approved', 'success'].includes(String(item.status).toLowerCase())));
            const statusHtml = showStatus ? `<span class="ua-activity-status ${getStatusClass(item.status)}">${getStatusLabel(item.status)}</span>` : '';
            const coinsUsedText = item.coinsUsed ? ` (${(Number(item.coinsUsed) || 0).toLocaleString('en-IN')} coins)` : '';

            return `
                <div class="ua-activity-item">
                    <div class="ua-activity-icon ${item.type}">${icon}</div>
                    <div class="ua-activity-details">
                        <div class="ua-activity-label">${escapeHtml(item.label)}${coinsUsedText}</div>
                        <div class="ua-activity-time">${formatDate(item.timestamp)}</div>
                        ${statusHtml}
                    </div>
                    ${valueHtml}
                </div>`;
        }).join('');
    } else {
        activityList.innerHTML = '<div class="ua-empty-state">No activity records</div>';
    }
}

// Toggle earnings expandable
function toggleEarningsExpand(header) {
    const content = header.nextElementSibling;
    const arrow = header.querySelector('.ua-expand-arrow');
    if (content.style.display === 'none') {
        content.style.display = 'block';
        arrow.textContent = '▲';
    } else {
        content.style.display = 'none';
        arrow.textContent = '▼';
    }
}

// Show referral level users
async function showReferralLevel(level) {
    if (!currentApp || !currentUserId) return;

    const lookupParam = currentLookupType === 'email' ? 'email' : 'userId';
    const url = `/get-user-data?app=${encodeURIComponent(currentApp)}&${lookupParam}=${encodeURIComponent(currentUserId)}`;

    showLoading(true);

    try {
        const res = await fetch(url, {
            headers: {
                'Accept': 'application/json',
                'X-Requested-With': 'XMLHttpRequest'
            }
        });

        let json = null;
        const contentType = String(res.headers.get('content-type') || '').toLowerCase();
        if (contentType.includes('application/json')) {
            json = await res.json();
        } else {
            const text = await res.text();
            throw new Error(res.status === 403 ? 'Access denied: missing permission' : (text || `HTTP error ${res.status}`));
        }

        if (!res.ok || !json.success) {
            throw new Error(json.message || 'Failed to load referral data');
        }

        // Show modal with level users
        showReferralLevelModal(json.referralStats?.inviteHistory || [], level);
    } catch (err) {
        showAlert(err.message || 'Failed to load referral data');
    } finally {
        showLoading(false);
    }
}

function showReferralLevelModal(inviteHistory, level) {
    const levelUsers = inviteHistory.filter(inv => Number(inv.level) === level);

    const modal = document.getElementById('alert-modal');
    const messageEl = modal?.querySelector('.alert-message');
    const okBtn = document.getElementById('alert-ok');

    if (levelUsers.length > 0) {
        messageEl.innerHTML = `
            <div style="max-height: 400px; overflow-y: auto;">
                <h4 style="margin-bottom: 12px;">L${level} Users (${levelUsers.length})</h4>
                <table style="width: 100%; border-collapse: collapse; font-size: 13px;">
                    <thead>
                        <tr style="background: #f3f4f6;">
                            <th style="padding: 8px; text-align: left;">Email</th>
                            <th style="padding: 8px; text-align: left;">Coins</th>
                            <th style="padding: 8px; text-align: left;">Date</th>
                        </tr>
                    </thead>
                    <tbody>
                        ${levelUsers.map((inv) => `
                            <tr style="border-bottom: 1px solid #e5e7eb;">
                                <td style="padding: 8px;">${escapeHtml(inv.email || inv.referredEmail || inv.docId || inv.userId || 'N/A')}</td>
                                <td style="padding: 8px; color: #16a34a; font-weight: 700;">+${formatCoins(inv.coins || 0)} Coins (${coinsToInr(inv.coins || 0)})</td>
                                <td style="padding: 8px;">${formatDate(inv.firstLogin || inv.timestamp)}</td>
                            </tr>
                        `).join('')}
                    </tbody>
                </table>
            </div>
        `;
    } else {
        messageEl.innerHTML = `<div class="ua-empty-state">No L${level} referral users found</div>`;
    }

    if (modal) modal.style.display = 'flex';

    const closeModal = () => {
        if (modal) modal.style.display = 'none';
        okBtn?.removeEventListener('click', closeModal);
    };

    okBtn?.addEventListener('click', closeModal);
}

function switchTab(tabName) {
    document.querySelectorAll('.ua-tab').forEach(tab => {
        tab.classList.remove('active');
    });
    document.querySelector(`.ua-tab[onclick="switchTab('${tabName}')"]`)?.classList.add('active');

    document.querySelectorAll('.ua-tab-panel').forEach(panel => {
        panel.classList.remove('active');
    });
    document.getElementById(`ua-tab-${tabName}`)?.classList.add('active');

    if (tabName === 'super-offer') {
        loadUserSuperOfferData();
    }
}

let currentSuperOfferData = null;

function switchSoSubtab(tabName) {
    const tabs = ['pending', 'completed', 'removed', 'uninstalled', 'timeline'];
    tabs.forEach(t => {
        const btn = document.getElementById(`so-subtab-${t}`);
        const panel = document.getElementById(`so-panel-${t}`);
        if (btn) {
            if (t === tabName) {
                btn.style.background = '#3b82f6';
                btn.style.color = '#ffffff';
            } else {
                btn.style.background = '#e2e8f0';
                btn.style.color = '#475569';
            }
        }
        if (panel) {
            panel.style.display = t === tabName ? 'block' : 'none';
        }
    });
}

function getSoMethodBadge(m) {
    const num = Number(m) || 4;
    if (num === 1) {
        return `<span style="background: #e0f2fe; color: #0369a1; border: 1px solid #bae6fd; padding: 3px 8px; border-radius: 6px; font-size: 11px; font-weight: 800; white-space: nowrap; display: inline-flex; align-items: center; gap: 4px;"><i class="fa-solid fa-play" style="font-size: 9px;"></i> Method 1</span>`;
    } else if (num === 2) {
        return `<span style="background: #f0fdf4; color: #15803d; border: 1px solid #bbf7d0; padding: 3px 8px; border-radius: 6px; font-size: 11px; font-weight: 800; white-space: nowrap; display: inline-flex; align-items: center; gap: 4px;"><i class="fa-solid fa-download" style="font-size: 9px;"></i> Method 2</span>`;
    } else if (num === 3) {
        return `<span style="background: #faf5ff; color: #7e22ce; border: 1px solid #e9d5ff; padding: 3px 8px; border-radius: 6px; font-size: 11px; font-weight: 800; white-space: nowrap; display: inline-flex; align-items: center; gap: 4px;"><i class="fa-solid fa-list-check" style="font-size: 9px;"></i> Method 3</span>`;
    } else {
        return `<span style="background: #fffbeb; color: #b45309; border: 1px solid #fde68a; padding: 3px 8px; border-radius: 6px; font-size: 11px; font-weight: 800; white-space: nowrap; display: inline-flex; align-items: center; gap: 4px;"><i class="fa-solid fa-camera" style="font-size: 9px;"></i> Method 4</span>`;
    }
}

window.onSuperOfferUnlockedChanged = function(val) {
    const badgeEl = document.getElementById('ua-task-unlocked-method-badge');
    if (!badgeEl) return;
    if (val === 'true') {
        const m = (currentUserData && currentUserData.user && (currentUserData.user.superOfferUnlockedMethod || currentUserData.user.superOfferActiveSnapshot?.activeMethod)) || 4;
        badgeEl.innerHTML = getSoMethodBadge(m);
        badgeEl.style.display = 'inline-block';
    } else {
        badgeEl.innerHTML = '';
        badgeEl.style.display = 'none';
    }
};

function openSoStatsModal(pkgName, soId = '') {
    try {
        if (!currentSuperOfferData || (!currentSuperOfferData.apps && !currentSuperOfferData.pendingApps && !currentSuperOfferData.completedApps && !currentSuperOfferData.removedApps && !currentSuperOfferData.uninstalledApps)) return;
        const allAppsList = [
            ...(currentSuperOfferData.pendingApps || []),
            ...(currentSuperOfferData.completedApps || []),
            ...(currentSuperOfferData.removedApps || []),
            ...(currentSuperOfferData.uninstalledApps || []),
            ...(currentSuperOfferData.apps || [])
        ];
        const app = allAppsList.find(a => (soId && a.superOfferId === soId) || a.packageName === pkgName || a.appName === pkgName);
        if (!app) return;

        const globalConfig = currentSuperOfferData.superOfferConfig || {};
        const snapConfig = (app.configSnapshot && typeof app.configSnapshot === 'object') ? app.configSnapshot : {};
        const soConfig = { ...globalConfig, ...snapConfig };
        const activeMethod = Number(app.method || soConfig.activeMethod || (soConfig.screenshotVerificationEnabled === false ? 3 : 4));
        const isVerificationOn = (activeMethod === 3 || activeMethod === 4) && (app.isVerificationEnabled !== false) && (soConfig.superOfferVerificationEnabled !== false);
        const isScreenshotOn = isVerificationOn && (activeMethod === 4) && (soConfig.screenshotVerificationEnabled !== false);

        let configuredUsageSteps = [];
        if (activeMethod === 4) {
            configuredUsageSteps = (Array.isArray(soConfig.usageStepsM4) && soConfig.usageStepsM4.length > 0)
                ? soConfig.usageStepsM4
                : (Array.isArray(soConfig.usageSteps) && soConfig.usageSteps.length > 0 ? soConfig.usageSteps : []);
        } else if (activeMethod === 3) {
            configuredUsageSteps = (Array.isArray(soConfig.usageStepsM3) && soConfig.usageStepsM3.length > 0)
                ? soConfig.usageStepsM3
                : (Array.isArray(soConfig.usageSteps) && soConfig.usageSteps.length > 0 ? soConfig.usageSteps : []);
        } else {
            configuredUsageSteps = Array.isArray(soConfig.usageSteps) ? soConfig.usageSteps : [];
        }
        if ((!configuredUsageSteps || configuredUsageSteps.length === 0) && Array.isArray(app.steps?.usageSteps) && app.steps.usageSteps.length > 0) {
            configuredUsageSteps = app.steps.usageSteps;
        }

    const installCoins = (app.steps && app.steps.install && Number(app.steps.install.coins) > 0)
        ? Number(app.steps.install.coins)
        : (Number(soConfig.reward) || 0);

    const screenshotCoins = isScreenshotOn
        ? (Number(app.steps?.screenshot?.coins) || Number(soConfig.screenshotCoins) || 0)
        : 0;

    const usageCoins = isVerificationOn
        ? configuredUsageSteps.reduce((sum, st) => sum + (Number(st.coins) || 0), 0)
        : 0;

    const totalOfferCoins = app.totalOfferCoins || (installCoins + screenshotCoins + usageCoins);

    document.getElementById('soModalAppName').innerText = app.appName || app.packageName;
    document.getElementById('soModalPkgName').innerText = app.packageName || '';
    if (document.getElementById('soModalOfferId')) {
        document.getElementById('soModalOfferId').innerText = app.superOfferId ? `ID: ${app.superOfferId}` : 'ID: -';
    }

    const aSoId = (app.superOfferId || '').trim();

    // Match all related history records for this app / offer
    const appHistoryRecords = (currentSuperOfferData.history || []).filter(h => {
        const hSoId = (h.superOfferId || '').trim();
        if (aSoId && hSoId) return aSoId === hSoId;
        if (aSoId || hSoId) {
            const hPkg = (h.packageName || '').trim().toLowerCase();
            const aPkg = (app.packageName || '').trim().toLowerCase();
            if (hPkg && aPkg && hPkg === aPkg) return true;
            return false;
        }
        const hPkg = (h.packageName || '').trim().toLowerCase();
        const aPkg = (app.packageName || '').trim().toLowerCase();
        const hName = (h.appName || '').trim().toLowerCase();
        const aName = (app.appName || '').trim().toLowerCase();
        return (hPkg && aPkg && hPkg === aPkg) || (hName && aName && hName === aName);
    });

    const hasUsageDone = appHistoryRecords.some(h => {
        const isUsage = (h.stepType === 'usage' || h.stepType === 'daily_usage' || h.stepNumber >= 3);
        return isUsage && (h.status === 'completed' || h.status === 'approved' || Boolean(h.completedAt) || Number(h.coins) > 0);
    });

    const isAppActuallyApproved = (app.steps?.screenshot?.status === 'approved' || app.steps?.screenshot?.status === 'completed' || hasUsageDone);
    const resolvedStatus = (app.status === 'rejected' && isAppActuallyApproved) ? 'in_progress' : (app.status || 'in_progress');
    const isAppRemoved = resolvedStatus === 'removed' || resolvedStatus === 'uninstalled' || app.status === 'removed' || app.status === 'uninstalled';

    // Find deduction & removal history records
    const deductionRecords = appHistoryRecords.filter(h => {
        const isDeduction = h.stepType === 'deduction' || Number(h.coins) < 0 || (h.rejectionReason && /deduct/i.test(h.rejectionReason));
        const isRemovedStep = h.stepType === 'removed' || h.stepType === 'uninstalled' || h.stepNumber === 99;
        return isDeduction || isRemovedStep;
    });

    const totalDeductedCoins = deductionRecords.reduce((sum, h) => {
        const c = Number(h.coins) || 0;
        return sum + (c < 0 ? Math.abs(c) : 0);
    }, 0);

    const statusBg = resolvedStatus === 'completed' ? '#dcfce7' :
                     (resolvedStatus === 'rejected' ? '#fee2e2' :
                     (resolvedStatus === 'removed' ? '#fee2e2' :
                     (resolvedStatus === 'uninstalled' ? '#f1f5f9' : '#fef3c7')));

    const statusColor = resolvedStatus === 'completed' ? '#15803d' :
                       (resolvedStatus === 'rejected' ? '#dc2626' :
                       (resolvedStatus === 'removed' ? '#dc2626' :
                       (resolvedStatus === 'uninstalled' ? '#64748b' : '#d97706')));

    const snap = app.configSnapshot || (currentSuperOfferData.userActiveSnapshot?.packageName === app.packageName ? currentSuperOfferData.userActiveSnapshot : null);
    const hasSnap = Boolean(snap && typeof snap === 'object' && Object.keys(snap).length > 0);
    let isSnapshotMatched = false;

    if (hasSnap) {
        const snapMethod = Number(snap.activeMethod || snap.method || (snap.screenshotVerificationEnabled === false ? 3 : 4));
        const appMethod = Number(app.method || activeMethod);
        const pkgMatch = !snap.packageName || snap.packageName === app.packageName;
        if (snapMethod === appMethod && pkgMatch) {
            isSnapshotMatched = true;
        } else {
            isSnapshotMatched = false;
        }
    } else {
        isSnapshotMatched = false;
    }

    const snapBadge = isSnapshotMatched
        ? `<span style="background: #dcfce7; color: #15803d; border: 1.5px solid #86efac; padding: 3px 9px; border-radius: 6px; font-size: 11px; font-weight: 800; display: inline-flex; align-items: center; gap: 4px;" title="Snapshot configuration matched this offer"><i class="fa-solid fa-circle-check"></i> Snapshot Matched: True</span>`
        : `<span style="background: #fee2e2; color: #dc2626; border: 1.5px solid #fca5a5; padding: 3px 9px; border-radius: 6px; font-size: 11px; font-weight: 800; display: inline-flex; align-items: center; gap: 4px;" title="No snapshot recorded or configuration mismatch"><i class="fa-solid fa-circle-xmark"></i> Snapshot Matched: False</span>`;

    const startedOfferDate = (app.steps && app.steps.install && app.steps.install.completedAt)
        ? new Date(app.steps.install.completedAt).toLocaleString('en-IN')
        : (app.createdAt ? new Date(app.createdAt).toLocaleString('en-IN') : '-');
    const lastOfferDate = app.lastActivityAt
        ? new Date(app.lastActivityAt).toLocaleString('en-IN')
        : (app.completedAt ? new Date(app.completedAt).toLocaleString('en-IN') : startedOfferDate);

    document.getElementById('soModalOverallStatus').innerHTML = `
        <div style="display: flex; flex-direction: column; gap: 6px;">
            <div style="display: flex; align-items: center; gap: 8px; flex-wrap: wrap;">
                <span style="font-size: 12px; color: #64748b; font-weight: 600;">Overall Status:</span>
                <span style="background: ${statusBg}; color: ${statusColor}; padding: 3px 10px; border-radius: 6px; font-size: 11px; font-weight: 800; text-transform: uppercase;">
                    ${resolvedStatus.replace('_', ' ')}
                </span>
                ${getSoMethodBadge(app.method || activeMethod)}
                ${snapBadge}
            </div>
            <div style="font-size: 11px; color: #64748b; display: flex; gap: 14px; flex-wrap: wrap; margin-top: 2px;">
                <span><i class="fa-regular fa-calendar-plus" style="margin-right: 4px;"></i><b>Started:</b> ${startedOfferDate}</span>
                <span><i class="fa-regular fa-calendar-check" style="margin-right: 4px;"></i><b>${resolvedStatus === 'completed' ? 'Completed' : 'Last Activity'}:</b> ${lastOfferDate}</span>
            </div>
        </div>
        <div style="text-align: right;">
            <div style="font-size: 11.5px; color: #64748b; font-weight: 700; text-transform: uppercase;">
                Total Reward: <span style="color: #0f172a; font-weight: 800; font-size: 13.5px;">🪙 ${formatCoins(totalOfferCoins)} Coins (${coinsToInr(totalOfferCoins)})</span>
            </div>
            ${isAppRemoved ? `
                <div style="font-weight: 800; color: #dc2626; font-size: 14px; margin-top: 2px;">
                    🪙 ${totalDeductedCoins > 0 ? `-${formatCoins(totalDeductedCoins)} Coins (-${coinsToInr(totalDeductedCoins)})` : (app.totalCoinsEarned ? `-${formatCoins(app.totalCoinsEarned)} Coins (-${coinsToInr(app.totalCoinsEarned)})` : '0 Coins')} Deducted
                </div>
                <div style="font-size: 11px; color: #64748b; font-weight: 600;">
                    (🪙 ${formatCoins(app.totalCoinsEarned || totalDeductedCoins || 0)} Coins / ${coinsToInr(app.totalCoinsEarned || totalDeductedCoins || 0)} Earned Before Removal)
                </div>
            ` : `
                <div style="font-weight: 800; color: #15803d; font-size: 14px; margin-top: 2px;">
                    🪙 ${formatCoins(resolvedStatus === 'completed' ? totalOfferCoins : (app.totalCoinsEarned || 0))} Coins (${coinsToInr(resolvedStatus === 'completed' ? totalOfferCoins : (app.totalCoinsEarned || 0))}) Earned
                </div>
            `}
        </div>
    `;

    // Remove top generic cooldown section (per user request)
    const cooldownSectionEl = document.getElementById('soModalCooldownSection');
    if (cooldownSectionEl) {
        cooldownSectionEl.innerHTML = '';
        cooldownSectionEl.style.display = 'none';
    }
    if (window.soCooldownTimerInterval) {
        clearInterval(window.soCooldownTimerInterval);
        window.soCooldownTimerInterval = null;
    }

    // Render Steps
    const stepsListEl = document.getElementById('soModalStepsList');
    let stepsHtml = '';

    // Step 1: Install & Claim
    const installDone = (app.steps && app.steps.install && (app.steps.install.status === 'completed' || Boolean(app.steps.install.completedAt) || Number(app.steps.install.coins) > 0)) || app.status === 'completed';
    const installDate = (app.steps && app.steps.install && app.steps.install.completedAt)
        ? new Date(app.steps.install.completedAt).toLocaleString('en-IN')
        : (app.lastActivityAt ? new Date(app.lastActivityAt).toLocaleString('en-IN') : '-');
    stepsHtml += `
        <div style="padding: 12px; border-radius: 10px; border: 1.5px solid ${installDone ? '#bbf7d0' : '#e2e8f0'}; background: ${installDone ? '#f0fdf4' : '#ffffff'};">
            <div style="display: flex; justify-content: space-between; align-items: center;">
                <div>
                    <strong style="color: #0f172a; font-size: 13.5px;">Step 1: Install App & Initial Launch</strong>
                    <div style="font-size: 11.5px; color: #64748b; margin-top: 2px;">Reward: 🪙 ${formatCoins(installCoins)} Coins (${coinsToInr(installCoins)}) | Completed: ${installDate}</div>
                </div>
                <div style="text-align: right;">
                    <span style="background: ${installDone ? '#dcfce7' : '#f1f5f9'}; color: ${installDone ? '#15803d' : '#64748b'}; padding: 3px 8px; border-radius: 6px; font-size: 11px; font-weight: 800;">
                        ${installDone ? '✓ COMPLETED' : (isAppRemoved ? 'NOT COMPLETED' : 'IN PROGRESS')}
                    </span>
                    <span style="font-size: 10.5px; color: ${installDone ? '#15803d' : '#64748b'}; font-weight: 700; margin-top: 3px; display: block; text-align: right;">${installDate}</span>
                </div>
            </div>
        </div>
    `;

    // IF Super Offer Verification is ON: Show Step 2 (Proof) & Multi-Step Usage Pipeline!
    if (isVerificationOn) {
        let scStatus = 'locked';
        // Step 2: Screenshot Proof Verification (ONLY IF ENABLED IN CONFIG/SNAPSHOT)
        if (isScreenshotOn) {
            const sc = app.steps ? app.steps.screenshot : null;
            const scWasApproved = Boolean(
                sc && (sc.status === 'approved' || sc.status === 'completed' || Boolean(sc.completedAt) || Number(sc.coins) > 0 || hasUsageDone)
            );
            const scWasRejected = Boolean(sc && sc.status === 'rejected');

            if (isAppRemoved) {
                if (scWasApproved) {
                    scStatus = 'approved';
                } else if (scWasRejected) {
                    scStatus = 'rejected';
                } else if (sc && sc.imageUrl) {
                    scStatus = 'removed';
                } else {
                    scStatus = 'locked';
                }
            } else {
                scStatus = (sc && sc.status && sc.status !== 'not_submitted' && sc.status !== 'not_done') ? sc.status : (installDone ? 'pending_upload' : 'locked');
                if (scStatus === 'completed' && (!sc || !sc.imageUrl)) {
                    scStatus = installDone ? 'pending_upload' : 'locked';
                }
                if (hasUsageDone && scStatus !== 'approved' && scStatus !== 'completed' && scStatus !== 'pending_proof' && scStatus !== 'pending') {
                    scStatus = 'approved';
                }
            }

            const scColor = (scStatus === 'approved' || scStatus === 'completed') ? '#15803d' :
                            (scStatus === 'rejected' ? '#dc2626' :
                            (scStatus === 'removed' ? '#dc2626' :
                            (scStatus === 'locked' ? '#64748b' : '#d97706')));

            const scBg = (scStatus === 'approved' || scStatus === 'completed') ? '#dcfce7' :
                         (scStatus === 'rejected' ? '#fee2e2' :
                         (scStatus === 'removed' ? '#fee2e2' :
                         (scStatus === 'locked' ? '#f1f5f9' : '#fef3c7')));

            const scLabel = (scStatus === 'approved' || scStatus === 'completed') ? '✓ APPROVED' :
                            (scStatus === 'rejected' ? 'REJECTED' :
                            (scStatus === 'removed' ? 'REMOVED (PENDING)' :
                            (scStatus === 'pending_upload' ? 'WAITING PROOF' :
                            (scStatus === 'locked' ? (isAppRemoved ? 'NOT SUBMITTED' : 'LOCKED') : 'UNDER REVIEW'))));

            let scImgHtml = '';
            if (sc && sc.imageUrl) {
                scImgHtml = `
                    <div style="margin-top: 10px;">
                        <span style="font-size: 11.5px; color: #64748b; font-weight: 600;">Uploaded Proof Screenshot:</span><br>
                        <img src="${sc.imageUrl}" style="width: 80px; height: 80px; object-fit: cover; border-radius: 8px; border: 1.5px solid #cbd5e1; margin-top: 4px; cursor: pointer;" onclick="window.open('${sc.imageUrl}', '_blank')">
                    </div>
                `;
            }

            const proofTargetId = sc?.proofId || app.packageName;
            const canActionProof = Boolean(!isAppRemoved && sc && (sc.imageUrl || sc.status !== 'locked' || sc.proofId));

            let scActionButtons = '';
            if (canActionProof) {
                if (scStatus === 'approved' || scStatus === 'completed') {
                    scActionButtons = `
                        <div style="display: flex; gap: 8px; margin-top: 10px; align-items: center; flex-wrap: wrap;">
                            <span style="background: #dcfce7; color: #15803d; padding: 4px 10px; border-radius: 6px; font-size: 11.5px; font-weight: 800; display: inline-flex; align-items: center; gap: 4px;">
                                <i class="fa-solid fa-circle-check"></i> Proof Approved
                            </span>
                            <button type="button" onclick="openRejectModalFromStats('${proofTargetId}', '${escapeHtml(app.appName || app.packageName)}', '${app.packageName}')" style="background: #fee2e2; color: #dc2626; border: 1px solid #fca5a5; padding: 5px 12px; border-radius: 6px; font-size: 11.5px; font-weight: 700; cursor: pointer; display: inline-flex; align-items: center; gap: 4px;">
                                <i class="fa-solid fa-rotate-left"></i> Change to Reject
                            </button>
                        </div>
                    `;
                } else {
                    scActionButtons = `
                        <div style="display: flex; gap: 8px; margin-top: 10px; align-items: center; flex-wrap: wrap;">
                            <button type="button" onclick="openApproveModalFromStats('${proofTargetId}', '${escapeHtml(app.appName || app.packageName)}', ${screenshotCoins}, '${app.packageName}')" style="background: #16a34a; color: #fff; padding: 6px 14px; border-radius: 6px; border: none; font-size: 12px; font-weight: 700; cursor: pointer; display: inline-flex; align-items: center; gap: 4px;">
                                <i class="fa-solid fa-check"></i> Approve Proof (+${screenshotCoins} 🪙)
                            </button>
                            <button type="button" onclick="openRejectModalFromStats('${proofTargetId}', '${escapeHtml(app.appName || app.packageName)}', '${app.packageName}')" style="background: #ef4444; color: #fff; padding: 6px 14px; border-radius: 6px; border: none; font-size: 12px; font-weight: 700; cursor: pointer; display: inline-flex; align-items: center; gap: 4px;">
                                <i class="fa-solid fa-xmark"></i> Reject Proof
                            </button>
                        </div>
                    `;
                }
            }

            const scSubmittedDate = (sc?.submittedAt || sc?.createdAt) ? new Date(sc.submittedAt || sc.createdAt).toLocaleString('en-IN') : null;
            const scReviewedDate = (sc?.completedAt || sc?.reviewedAt) ? new Date(sc.completedAt || sc.reviewedAt).toLocaleString('en-IN') : null;

            let scTimeHtml = '';
            let scRightSubtext = '';

            if (scStatus === 'approved' || scStatus === 'completed' || scWasApproved) {
                const primaryDate = scReviewedDate || scSubmittedDate || installDate;
                scTimeHtml = ` | Approved: ${primaryDate}`;
                if (scSubmittedDate && scReviewedDate && scSubmittedDate !== scReviewedDate) {
                    scTimeHtml = ` | Submitted: ${scSubmittedDate} | Approved: ${scReviewedDate}`;
                }
                scRightSubtext = `<span style="font-size: 10.5px; color: #15803d; font-weight: 700; margin-top: 3px; display: block; text-align: right;">${primaryDate}</span>`;
            } else if (scStatus === 'rejected' || scWasRejected) {
                const rejDate = scReviewedDate || scSubmittedDate || '-';
                scTimeHtml = ` | Rejected: ${rejDate}`;
                if (scSubmittedDate && scReviewedDate && scSubmittedDate !== scReviewedDate) {
                    scTimeHtml = ` | Submitted: ${scSubmittedDate} | Rejected: ${scReviewedDate}`;
                }
                scRightSubtext = `<span style="font-size: 10.5px; color: #dc2626; font-weight: 700; margin-top: 3px; display: block; text-align: right;">${rejDate}</span>`;
            } else if (scSubmittedDate) {
                scTimeHtml = ` | Submitted: ${scSubmittedDate}`;
                scRightSubtext = `<span style="font-size: 10.5px; color: ${isAppRemoved ? '#dc2626' : '#d97706'}; font-weight: 700; margin-top: 3px; display: block; text-align: right;">${scSubmittedDate}</span>`;
            }

            stepsHtml += `
                <div style="padding: 12px; border-radius: 10px; border: 1.5px solid ${scStatus === 'approved' || scStatus === 'completed' ? '#bbf7d0' : (scStatus === 'rejected' ? '#fca5a5' : '#e2e8f0')}; background: ${scStatus === 'approved' || scStatus === 'completed' ? '#f0fdf4' : (scStatus === 'rejected' ? '#fef2f2' : '#ffffff')}; margin-top: 10px;">
                    <div style="display: flex; justify-content: space-between; align-items: center;">
                        <div>
                            <strong style="color: #0f172a; font-size: 13.5px;">Step 2: Screenshot Proof Verification</strong>
                            <div style="font-size: 11.5px; color: #64748b; margin-top: 2px;">Reward: 🪙 ${screenshotCoins} Coins${scTimeHtml}</div>
                            ${sc && sc.rejectionReason && scStatus === 'rejected' ? `<div style="font-size: 11.5px; color: #dc2626; margin-top: 2px;">Rejection Reason: ${sc.rejectionReason}</div>` : ''}
                        </div>
                        <div style="text-align: right;">
                            <span style="background: ${scBg}; color: ${scColor}; padding: 3px 8px; border-radius: 6px; font-size: 11px; font-weight: 800; text-transform: uppercase;">
                                ${scLabel}
                            </span>
                            ${scRightSubtext}
                        </div>
                    </div>
                    ${scImgHtml}
                    ${scActionButtons}
                </div>
            `;
        }

        let previousUsageDone = isScreenshotOn ? (scStatus === 'approved' || scStatus === 'completed') : installDone;
        configuredUsageSteps.forEach((st, idx) => {
            const stepNum = isScreenshotOn ? (idx + 3) : (idx + 2);
            const serverStep = (app.steps && Array.isArray(app.steps.usageSteps)) ? app.steps.usageSteps[idx] : null;

            const userHistoryStep = (currentSuperOfferData.history || []).find(h => {
                const hSoId = (h.superOfferId || '').trim();
                if (aSoId && hSoId) {
                    if (aSoId !== hSoId) return false;
                    if (h.stepName && st.name) {
                        return h.stepName.trim().toLowerCase() === st.name.trim().toLowerCase();
                    }
                    return (h.stepNumber === stepNum || (h.stepType === 'usage' && h.stepNumber === (idx + 1)));
                }
                if (aSoId || hSoId) return false;
                const isSameApp = (h.packageName === app.packageName || h.appName === app.appName);
                if (!isSameApp) return false;

                // Match by exact stepName first if both present
                if (h.stepName && st.name) {
                    return h.stepName.trim().toLowerCase() === st.name.trim().toLowerCase();
                }
                // Fallback to stepNumber
                return (h.stepNumber === stepNum || (h.stepType === 'usage' && h.stepNumber === (idx + 1)));
            });

            const isStepDone = Boolean(
                st.completed === true || st.isCompleted === true ||
                (serverStep && (serverStep.status === 'completed' || serverStep.status === 'approved' || (isAppRemoved && serverStep.completedAt))) ||
                (userHistoryStep && (userHistoryStep.status === 'completed' || userHistoryStep.status === 'approved' || (isAppRemoved && (userHistoryStep.completedAt || Number(userHistoryStep.coins) > 0))))
            );
            const isStepSkipped = serverStep
                ? (serverStep.status === 'skipped')
                : (st.status === 'skipped' || (userHistoryStep && userHistoryStep.status === 'skipped'));
            const isStepInProgress = !isStepDone && !isStepSkipped && Boolean(
                st.readyToClaim === true ||
                st.adminStatus === 'in_progress' ||
                (serverStep && serverStep.status === 'in_progress') ||
                (userHistoryStep && userHistoryStep.status === 'in_progress')
            );
            const isStepPending = !isStepDone && !isStepSkipped && !isStepInProgress && previousUsageDone;
            const isStepLocked = !isStepDone && !isStepSkipped && !isStepInProgress && !previousUsageDone;

            let stColor = '#64748b';
            let stBg = '#f1f5f9';
            let stLabel = isAppRemoved ? 'NOT COMPLETED' : 'LOCKED';
            let stBorder = '#e2e8f0';
            let stCardBg = '#ffffff';

            if (isStepDone) {
                stColor = '#15803d';
                stBg = '#dcfce7';
                stLabel = '✓ COMPLETED';
                stBorder = '#bbf7d0';
                stCardBg = '#f0fdf4';
            } else if (isStepSkipped) {
                stColor = '#b91c1c';
                stBg = '#fee2e2';
                stLabel = 'SKIPPED (0 🪙)';
                stBorder = '#fca5a5';
                stCardBg = '#fef2f2';
            } else if (isStepInProgress) {
                stColor = isAppRemoved ? '#64748b' : '#0284c7';
                stBg = isAppRemoved ? '#f1f5f9' : '#e0f2fe';
                stLabel = isAppRemoved ? 'NOT COMPLETED' : '⚡ IN PROGRESS (READY TO CLAIM)';
                stBorder = isAppRemoved ? '#e2e8f0' : '#7dd3fc';
                stCardBg = isAppRemoved ? '#ffffff' : '#f0f9ff';
            } else if (isStepPending) {
                stColor = isAppRemoved ? '#64748b' : '#d97706';
                stBg = isAppRemoved ? '#f1f5f9' : '#fef3c7';
                stLabel = isAppRemoved ? 'NOT COMPLETED' : 'PENDING';
                stBorder = isAppRemoved ? '#e2e8f0' : '#fde68a';
                stCardBg = isAppRemoved ? '#ffffff' : '#fffbeb';
            }

            const priorStepCompletedForThisRow = previousUsageDone;
            previousUsageDone = isStepDone || isStepSkipped;

            const rawCd = serverStep?.cooldownSeconds !== undefined
                ? Number(serverStep.cooldownSeconds)
                : (st.cooldownSeconds !== undefined ? Number(st.cooldownSeconds) : (Number(st.hoursGap) > 100 ? Number(st.hoursGap) : (Number(st.hoursGap) * 3600) || 0));
            const cooldownGapSec = Math.max(0, rawCd || 0);
            let cooldownFormatted = '0s';
            if (cooldownGapSec > 0) {
                if (cooldownGapSec < 60) cooldownFormatted = `${cooldownGapSec}s`;
                else if (cooldownGapSec < 3600) cooldownFormatted = `${Math.round(cooldownGapSec / 60)} mins`;
                else if (cooldownGapSec % 3600 === 0) cooldownFormatted = `${Math.round(cooldownGapSec / 3600)} hrs`;
                else cooldownFormatted = `${(cooldownGapSec / 3600).toFixed(1)} hrs`;
            }

            // Determine predTimeMs (when cooldown started for this step) & unlockMs for live ticking countdown
            let predTimeMs = 0;
            if (idx === 0) {
                if (isScreenshotOn) {
                    const scSubmitted = (app.steps?.screenshot?.submittedAt || app.steps?.screenshot?.createdAt);
                    const scReviewed = (app.steps?.screenshot?.completedAt || app.steps?.screenshot?.reviewedAt);
                    predTimeMs = scReviewed ? new Date(scReviewed).getTime() : (scSubmitted ? new Date(scSubmitted).getTime() : 0);
                } else {
                    predTimeMs = app.steps?.install?.completedAt ? new Date(app.steps.install.completedAt).getTime() : 0;
                }
            } else {
                const prevServerStep = (app.steps && Array.isArray(app.steps.usageSteps)) ? app.steps.usageSteps[idx - 1] : null;
                if (prevServerStep && (prevServerStep.status === 'completed' || prevServerStep.status === 'approved' || prevServerStep.status === 'skipped') && prevServerStep.completedAt) {
                    predTimeMs = new Date(prevServerStep.completedAt).getTime();
                } else {
                    const prevStepConfig = configuredUsageSteps[idx - 1];
                    const prevStepNum = isScreenshotOn ? (idx + 2) : (idx + 1);
                    const prevStepHistory = (currentSuperOfferData.history || []).find(h => {
                        const hSoId = (h.superOfferId || '').trim();
                        if (aSoId && hSoId) {
                            if (aSoId !== hSoId) return false;
                            if (h.stepName && prevStepConfig?.name && h.stepName.trim().toLowerCase() === prevStepConfig.name.trim().toLowerCase()) return true;
                            return (h.stepNumber === prevStepNum || (h.stepType === 'usage' && h.stepNumber === idx));
                        }
                        if (aSoId || hSoId) return false;
                        const isSame = (h.packageName === app.packageName || h.appName === app.appName);
                        if (!isSame) return false;
                        if (h.stepName && prevStepConfig?.name && h.stepName.trim().toLowerCase() === prevStepConfig.name.trim().toLowerCase()) return true;
                        return (h.stepNumber === prevStepNum || (h.stepType === 'usage' && h.stepNumber === idx));
                    });
                    if (prevStepHistory && (prevStepHistory.status === 'completed' || prevStepHistory.status === 'approved' || prevStepHistory.status === 'skipped')) {
                        predTimeMs = new Date(prevStepHistory.completedAt || prevStepHistory.createdAt).getTime();
                    }
                }
            }
            if (Number.isNaN(predTimeMs)) predTimeMs = 0;

            const unlockMs = (predTimeMs > 0 && cooldownGapSec > 0) ? (predTimeMs + (cooldownGapSec * 1000)) : 0;
            let leftCooldownBadge = '';
            if (!isAppRemoved && cooldownGapSec > 0 && !isStepDone && !isStepSkipped && !isStepInProgress) {
                if (priorStepCompletedForThisRow && unlockMs > 0) {
                    const remMs = unlockMs - Date.now();
                    if (remMs > 0) {
                        leftCooldownBadge = `<span class="so-live-cd-badge" data-unlock-ms="${unlockMs}" style="background: #fef3c7; color: #b45309; border: 1px solid #fde68a; padding: 1px 6px; border-radius: 4px; font-size: 10px; font-weight: 800; margin-left: 5px; font-variant-numeric: tabular-nums;">⏳ ${formatLiveCountdownMs(remMs)} left</span>`;
                    } else {
                        leftCooldownBadge = `<span style="background: #dcfce7; color: #15803d; padding: 1px 6px; border-radius: 4px; font-size: 10px; font-weight: 800; margin-left: 5px;">✓ 0s left</span>`;
                    }
                } else if (!priorStepCompletedForThisRow) {
                    leftCooldownBadge = `<span style="background: #e2e8f0; color: #475569; padding: 1px 6px; border-radius: 4px; font-size: 10px; font-weight: 700; margin-left: 5px;">⏸ Starts after Step ${stepNum - 1}</span>`;
                }
            }

            const currentStepEditStatus = isStepDone ? 'completed' : (isStepInProgress ? 'in_progress' : 'pending');
            const stepRewardCoins = Number(st.coins) || 0;
            const safePkgAttr = escapeHtml(app.packageName || '');
            const safeSoIdAttr = escapeHtml(aSoId || '');
            const safeStepNameAttr = escapeHtml(st.name || `Step ${stepNum}`);

            const editCooldownBtn = !isAppRemoved ? `
                <button type="button" onclick="openStepCooldownModal('${safePkgAttr}', ${idx}, ${stepNum}, '${safeStepNameAttr}', ${cooldownGapSec}, '${currentStepEditStatus}', '${safeSoIdAttr}', ${stepRewardCoins}, ${predTimeMs}, ${priorStepCompletedForThisRow ? 'true' : 'false'})" style="background: #0284c7; color: #ffffff; border: none; padding: 2px 7px; border-radius: 4px; font-size: 10px; font-weight: 700; cursor: pointer; margin-left: 6px; display: inline-flex; align-items: center; gap: 3px; transition: all 0.2s;" title="Edit this step's status & cooldown">
                    <i class="fa-solid fa-pen-to-square"></i> Edit
                </button>
            ` : '';

            const cooldownPillHtml = `
                <span style="display: inline-flex; align-items: center; background: #f1f5f9; border: 1px solid #cbd5e1; padding: 2px 8px; border-radius: 6px; font-size: 11px; font-weight: 700; color: #334155; margin-left: 6px; vertical-align: middle;">
                    <i class="fa-regular fa-clock" style="color: #64748b; margin-right: 4px;"></i> Cooldown: <b style="margin-left: 3px; color: #0f172a;">${cooldownFormatted}</b>
                    ${leftCooldownBadge}
                    ${editCooldownBtn}
                </span>
            `;

            const usageSec = st.usageSeconds !== undefined ? st.usageSeconds : ((st.minutes || 5) * 60);
            const usageText = usageSec < 60 ? `${usageSec}s` : `${Math.round(usageSec / 60)} Mins`;

            const usageDoneDate = isStepDone ? (serverStep?.completedAt ? new Date(serverStep.completedAt).toLocaleString('en-IN') :
                (userHistoryStep?.completedAt ? new Date(userHistoryStep.completedAt).toLocaleString('en-IN') :
                (userHistoryStep?.createdAt ? new Date(userHistoryStep.createdAt).toLocaleString('en-IN') :
                (userHistoryStep?.timestamp ? new Date(userHistoryStep.timestamp).toLocaleString('en-IN') : null)))) : null;

            let usageTimeText = '';
            let usageRightSubtext = '';

            if (isStepDone && usageDoneDate) {
                usageTimeText = ` | Completed: ${usageDoneDate}`;
                usageRightSubtext = `<span style="font-size: 10.5px; color: #15803d; font-weight: 700; margin-top: 3px; display: block; text-align: right;">${usageDoneDate}</span>`;
            } else if (isStepInProgress && userHistoryStep?.createdAt) {
                const startedDate = new Date(userHistoryStep.createdAt).toLocaleString('en-IN');
                usageTimeText = ` | Started: ${startedDate}`;
                usageRightSubtext = `<span style="font-size: 10.5px; color: #d97706; font-weight: 700; margin-top: 3px; display: block; text-align: right;">Started: ${startedDate}</span>`;
            }

            stepsHtml += `
                <div style="padding: 12px; border-radius: 10px; border: 1.5px solid ${stBorder}; background: ${stCardBg}; margin-top: 10px;">
                    <div style="display: flex; justify-content: space-between; align-items: center;">
                        <div>
                            <strong style="color: #0f172a; font-size: 13.5px;">Step ${stepNum}: ${st.name || `Usage Step ${idx + 1}`}</strong>
                            <div style="font-size: 11.5px; color: #64748b; margin-top: 3px; display: flex; align-items: center; flex-wrap: wrap; gap: 4px;">
                                <span>Target: ${usageText} Active Usage | Reward: 🪙 ${st.coins || 0} Coins</span>
                                ${cooldownPillHtml}
                                <span>${usageTimeText}</span>
                            </div>
                        </div>
                        <div style="text-align: right;">
                            <span style="background: ${stBg}; color: ${stColor}; padding: 3px 8px; border-radius: 6px; font-size: 11px; font-weight: 800;">
                                ${stLabel}
                            </span>
                            ${usageRightSubtext}
                        </div>
                    </div>
                </div>
            `;
        });
    }

    // Step Removal / Deduction History Section
    if (isAppRemoved || deductionRecords.length > 0) {
        stepsHtml += `
            <div style="margin-top: 14px; border-top: 2px dashed #fca5a5; padding-top: 12px;">
                <div style="font-size: 12px; font-weight: 800; color: #dc2626; text-transform: uppercase; margin-bottom: 8px; display: flex; align-items: center; gap: 6px;">
                    <i class="fa-solid fa-triangle-exclamation"></i> Removal & Deduction History
                </div>
        `;
        if (deductionRecords.length > 0) {
            deductionRecords.forEach(dh => {
                const isDeduction = Number(dh.coins) < 0 || dh.stepType === 'deduction';
                const dDate = dh.createdAt ? new Date(dh.createdAt).toLocaleString('en-IN') : '-';
                const dCoins = Number(dh.coins) || 0;
                stepsHtml += `
                    <div style="padding: 12px; border-radius: 10px; border: 1.5px solid #fca5a5; background: #fef2f2; margin-bottom: 8px;">
                        <div style="display: flex; justify-content: space-between; align-items: flex-start; gap: 10px;">
                            <div>
                                <strong style="color: #991b1b; font-size: 13.5px;">
                                    ${isDeduction ? '⚠️ Coins Deducted' : '🗑️ App Uninstalled / Removed'}
                                </strong>
                                <div style="font-size: 11.5px; color: #7f1d1d; margin-top: 3px;">
                                    ${dh.rejectionReason ? `<b>Reason:</b> ${dh.rejectionReason}` : (isDeduction ? 'Coins deducted due to app removal/uninstall' : 'App was uninstalled or removed by user')}
                                </div>
                            </div>
                            <div style="text-align: right; white-space: nowrap;">
                                ${isDeduction ? `
                                    <span style="background: #fee2e2; color: #dc2626; border: 1px solid #fca5a5; padding: 3px 8px; border-radius: 6px; font-size: 12px; font-weight: 800;">
                                        🪙 ${dCoins} COINS
                                    </span>
                                ` : `
                                    <span style="background: #fee2e2; color: #dc2626; padding: 3px 8px; border-radius: 6px; font-size: 11px; font-weight: 800;">
                                        REMOVED
                                    </span>
                                `}
                                <span style="font-size: 10.5px; color: #dc2626; font-weight: 700; margin-top: 3px; display: block;">${dDate}</span>
                            </div>
                        </div>
                    </div>
                `;
            });
        } else {
            stepsHtml += `
                <div style="padding: 12px; border-radius: 10px; border: 1.5px solid #fca5a5; background: #fef2f2;">
                    <div style="display: flex; justify-content: space-between; align-items: center;">
                        <div>
                            <strong style="color: #991b1b; font-size: 13.5px;">⚠️ Offer Removed / Uninstalled</strong>
                            <div style="font-size: 11.5px; color: #7f1d1d; margin-top: 2px;">This offer was uninstalled or removed before completing all retention requirements.</div>
                        </div>
                        <div style="text-align: right;">
                            <span style="background: #fee2e2; color: #dc2626; padding: 3px 8px; border-radius: 6px; font-size: 11px; font-weight: 800;">
                                REMOVED
                            </span>
                            <span style="font-size: 10.5px; color: #dc2626; font-weight: 700; margin-top: 3px; display: block;">${lastOfferDate}</span>
                        </div>
                    </div>
                </div>
            `;
        }
        stepsHtml += `</div>`;
    }

    stepsListEl.innerHTML = stepsHtml;

    tickSoLiveCountdowns();
    window.soCooldownTimerInterval = setInterval(tickSoLiveCountdowns, 1000);

    const modal = document.getElementById('soStatsModal');
    if (modal) modal.style.display = 'flex';
    } catch (err) {
        console.error('Error opening SO Stats Modal:', err);
    }
}

function formatLiveCountdownMs(ms) {
    if (!ms || ms <= 0) return '0s';
    const totalSec = Math.max(0, Math.ceil(ms / 1000));
    const hrs = Math.floor(totalSec / 3600);
    const mins = Math.floor((totalSec % 3600) / 60);
    const secs = totalSec % 60;
    if (hrs > 0) {
        return `${String(hrs).padStart(2, '0')}h ${String(mins).padStart(2, '0')}m ${String(secs).padStart(2, '0')}s`;
    }
    if (mins > 0) {
        return `${String(mins).padStart(2, '0')}m ${String(secs).padStart(2, '0')}s`;
    }
    return `${secs}s`;
}

function tickSoLiveCountdowns() {
    const now = Date.now();
    document.querySelectorAll('.so-live-cd-badge').forEach(el => {
        const unlockMs = Number(el.getAttribute('data-unlock-ms')) || 0;
        if (unlockMs <= 0) return;
        const remMs = unlockMs - now;
        if (remMs > 0) {
            el.textContent = `⏳ ${formatLiveCountdownMs(remMs)} left`;
            el.style.background = '#fef3c7';
            el.style.color = '#b45309';
            el.style.border = '1px solid #fde68a';
        } else {
            el.textContent = '✓ 0s left';
            el.style.background = '#dcfce7';
            el.style.color = '#15803d';
            el.style.border = 'none';
            el.removeAttribute('data-unlock-ms');
        }
    });
    if (currentEditStepInfo) {
        refreshEditModalLiveCountdown();
    }
}

function closeSoStatsModal() {
    if (window.soCooldownTimerInterval) {
        clearInterval(window.soCooldownTimerInterval);
        window.soCooldownTimerInterval = null;
    }
    const modal = document.getElementById('soStatsModal');
    if (modal) modal.style.display = 'none';
}

let isSoActionProcessing = false;
let currentEditStepInfo = null;

function openStepCooldownModal(packageName, stepIndex, stepNumber, stepName, currentCooldownSec, currentStatus = 'pending', superOfferId = '', stepCoins = 0, predTimeMs = 0, priorStepDone = true) {
    const normalizedStatus = (currentStatus === 'completed' || currentStatus === 'approved')
        ? 'completed'
        : (currentStatus === 'in_progress' ? 'in_progress' : 'pending');

    currentEditStepInfo = {
        packageName,
        superOfferId: String(superOfferId || '').trim(),
        stepIndex: Number(stepIndex),
        stepNumber: Number(stepNumber),
        stepName,
        currentCooldownSec: Number(currentCooldownSec) || 0,
        originalStatus: normalizedStatus,
        stepCoins: Number(stepCoins) || 0,
        predTimeMs: Number(predTimeMs) || 0,
        priorStepDone: Boolean(priorStepDone)
    };

    const modal = document.getElementById('soStepCooldownEditModal');
    const targetNameEl = document.getElementById('soStepCooldownTargetName');
    const pkgNameEl = document.getElementById('soStepCooldownPkgName');
    const inputValEl = document.getElementById('soStepCooldownValue');
    const unitEl = document.getElementById('soStepCooldownUnit');
    const statusSel = document.getElementById('soStepStatusSelect');
    const creditCheckbox = document.getElementById('soStepCreditCoinsCheckbox');
    const creditLabel = document.getElementById('soStepCreditCoinsLabel');
    const msgEl = document.getElementById('soStepCooldownMsg');

    if (targetNameEl) targetNameEl.textContent = `Step ${stepNumber}: ${stepName}`;
    if (pkgNameEl) pkgNameEl.textContent = packageName;
    if (msgEl) { msgEl.style.display = 'none'; msgEl.innerHTML = ''; }

    const sec = Number(currentCooldownSec) || 0;
    if (sec >= 3600 && sec % 3600 === 0) {
        if (inputValEl) inputValEl.value = sec / 3600;
        if (unitEl) unitEl.value = 'hours';
    } else if (sec >= 60 && sec % 60 === 0) {
        if (inputValEl) inputValEl.value = sec / 60;
        if (unitEl) unitEl.value = 'minutes';
    } else {
        if (inputValEl) inputValEl.value = sec;
        if (unitEl) unitEl.value = 'seconds';
    }

    if (statusSel) statusSel.value = normalizedStatus;
    if (creditCheckbox) creditCheckbox.checked = (normalizedStatus !== 'completed');
    if (creditLabel) {
        creditLabel.textContent = `Also credit +${Number(stepCoins) || 0} Coins to user wallet`;
    }

    onStepStatusSelectChange(true);
    refreshEditModalLiveCountdown();

    if (modal) modal.style.display = 'flex';
}

function onStepStatusSelectChange(isInitialLoad = false) {
    const statusSel = document.getElementById('soStepStatusSelect');
    const hintEl = document.getElementById('soStepStatusHint');
    const creditWrap = document.getElementById('soStepCreditCoinsWrap');
    const cdWrap = document.getElementById('soStepCooldownConfigWrap');
    const clearBtn = document.getElementById('btnStepClearCooldown');
    const inputValEl = document.getElementById('soStepCooldownValue');
    const unitEl = document.getElementById('soStepCooldownUnit');

    const val = statusSel ? statusSel.value : 'pending';
    const wasDone = currentEditStepInfo && currentEditStepInfo.originalStatus === 'completed';

    if (val === 'in_progress') {
        if (!isInitialLoad) {
            if (inputValEl) inputValEl.value = 0;
            if (unitEl) unitEl.value = 'seconds';
        }
        if (hintEl) {
            hintEl.style.color = '#0284c7';
            hintEl.textContent = 'App usage count will fill 100% and user will directly get the Claim button to claim coins.';
        }
        if (creditWrap) creditWrap.style.display = 'none';
        if (cdWrap) cdWrap.style.opacity = '0.6';
        if (clearBtn) clearBtn.style.display = 'none';
    } else if (val === 'completed') {
        if (hintEl) {
            hintEl.style.color = '#15803d';
            hintEl.textContent = 'Step will be marked ✓ COMPLETED (ticked) and user will move to the next step.';
        }
        if (creditWrap) {
            creditWrap.style.display = (!wasDone && (currentEditStepInfo?.stepCoins || 0) > 0) ? 'block' : 'none';
        }
        if (cdWrap) cdWrap.style.opacity = '0.6';
        if (clearBtn) clearBtn.style.display = 'none';
    } else {
        if (hintEl) {
            hintEl.style.color = '#64748b';
            hintEl.textContent = 'Normal pending state — user must use the app for the target minutes after cooldown.';
        }
        if (creditWrap) creditWrap.style.display = 'none';
        if (cdWrap) cdWrap.style.opacity = '1';
        if (clearBtn) clearBtn.style.display = 'inline-flex';
    }

    refreshEditModalLiveCountdown();
}

function refreshEditModalLiveCountdown() {
    const liveEl = document.getElementById('soStepEditLiveCountdown');
    if (!liveEl || !currentEditStepInfo) return;

    const statusSel = document.getElementById('soStepStatusSelect');
    const selectedStatus = statusSel ? statusSel.value : currentEditStepInfo.originalStatus;

    if (selectedStatus === 'completed') {
        liveEl.innerHTML = `<span style="background: #dcfce7; color: #15803d; padding: 3px 8px; border-radius: 6px;">✓ Completed</span>`;
        return;
    }
    if (selectedStatus === 'in_progress') {
        liveEl.innerHTML = `<span style="background: #e0f2fe; color: #0284c7; padding: 3px 8px; border-radius: 6px;">⚡ Ready to Claim (0s)</span>`;
        return;
    }

    const inputVal = Math.max(0, Number(document.getElementById('soStepCooldownValue')?.value) || 0);
    const unit = document.getElementById('soStepCooldownUnit')?.value || 'hours';
    let gapSec = 0;
    if (unit === 'hours') gapSec = Math.round(inputVal * 3600);
    else if (unit === 'minutes') gapSec = Math.round(inputVal * 60);
    else gapSec = Math.round(inputVal);

    if (gapSec <= 0) {
        liveEl.innerHTML = `<span style="background: #dcfce7; color: #15803d; padding: 3px 8px; border-radius: 6px;">✓ 0s left (Instant)</span>`;
        return;
    }

    if (!currentEditStepInfo.priorStepDone || currentEditStepInfo.predTimeMs <= 0) {
        liveEl.innerHTML = `<span style="background: #e2e8f0; color: #475569; padding: 3px 8px; border-radius: 6px;">⏸ Starts after prior step</span>`;
        return;
    }

    const unlockMs = currentEditStepInfo.predTimeMs + (gapSec * 1000);
    const remMs = unlockMs - Date.now();
    if (remMs > 0) {
        liveEl.innerHTML = `<span style="background: #fef3c7; color: #b45309; border: 1px solid #fde68a; padding: 3px 8px; border-radius: 6px; font-variant-numeric: tabular-nums;">⏳ ${formatLiveCountdownMs(remMs)} left</span>`;
    } else {
        liveEl.innerHTML = `<span style="background: #dcfce7; color: #15803d; padding: 3px 8px; border-radius: 6px;">✓ 0s left (Unlocked)</span>`;
    }
}

function closeStepCooldownModal() {
    const modal = document.getElementById('soStepCooldownEditModal');
    if (modal) modal.style.display = 'none';
    currentEditStepInfo = null;
}

function setStepCooldownPreset(val, unit) {
    const inputValEl = document.getElementById('soStepCooldownValue');
    const unitEl = document.getElementById('soStepCooldownUnit');
    if (inputValEl) inputValEl.value = val;
    if (unitEl) unitEl.value = unit;
    refreshEditModalLiveCountdown();
}

async function submitSaveStepCooldown() {
    if (!currentEditStepInfo) return;
    const effectiveUserId = currentUserData?.user?.userId || currentUserId;
    if (!effectiveUserId) {
        alert('Please search and select a user first');
        return;
    }

    const savedInfo = { ...currentEditStepInfo };
    const selectedStatus = document.getElementById('soStepStatusSelect')?.value || 'pending';
    const creditCoins = Boolean(document.getElementById('soStepCreditCoinsCheckbox')?.checked);

    const inputVal = Number(document.getElementById('soStepCooldownValue')?.value) || 0;
    const unit = document.getElementById('soStepCooldownUnit')?.value || 'hours';

    let totalSeconds = 0;
    if (unit === 'hours') totalSeconds = Math.round(inputVal * 3600);
    else if (unit === 'minutes') totalSeconds = Math.round(inputVal * 60);
    else totalSeconds = Math.round(inputVal);

    totalSeconds = selectedStatus === 'in_progress' ? 0 : Math.max(0, totalSeconds);

    const btn = document.getElementById('btnStepSaveCooldown');
    if (btn) {
        btn.disabled = true;
        btn.innerHTML = '<i class="fa-solid fa-spinner fa-spin"></i> Saving...';
    }

    try {
        const res = await fetch('/admin/super-offer/update-step-cooldown', {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({
                userId: effectiveUserId,
                packageName: savedInfo.packageName,
                superOfferId: savedInfo.superOfferId,
                stepIndex: savedInfo.stepIndex,
                stepNumber: savedInfo.stepNumber,
                cooldownSeconds: totalSeconds,
                stepStatus: selectedStatus,
                creditCoins: creditCoins,
                action: 'update'
            })
        });
        const data = await res.json();
        if (data.success) {
            closeStepCooldownModal();
            await loadUserSuperOfferData();
            openSoStatsModal(savedInfo.packageName, savedInfo.superOfferId);
        } else {
            alert(data.message || 'Failed to update step');
        }
    } catch (err) {
        console.error('Error saving step:', err);
        alert('Server error saving step: ' + (err.message || ''));
    } finally {
        if (btn) {
            btn.disabled = false;
            btn.innerHTML = '<i class="fa-solid fa-floppy-disk"></i> Save Changes';
        }
    }
}

async function submitClearStepCooldown() {
    if (!currentEditStepInfo) return;
    const effectiveUserId = currentUserData?.user?.userId || currentUserId;
    if (!effectiveUserId) {
        alert('Please search and select a user first');
        return;
    }

    const savedInfo = { ...currentEditStepInfo };
    const btn = document.getElementById('btnStepClearCooldown');
    if (btn) {
        btn.disabled = true;
        btn.innerHTML = '<i class="fa-solid fa-spinner fa-spin"></i> Clearing...';
    }

    try {
        const res = await fetch('/admin/super-offer/update-step-cooldown', {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({
                userId: effectiveUserId,
                packageName: savedInfo.packageName,
                superOfferId: savedInfo.superOfferId,
                stepIndex: savedInfo.stepIndex,
                stepNumber: savedInfo.stepNumber,
                cooldownSeconds: 0,
                action: 'clear'
            })
        });
        const data = await res.json();
        if (data.success) {
            closeStepCooldownModal();
            await loadUserSuperOfferData();
            openSoStatsModal(savedInfo.packageName, savedInfo.superOfferId);
        } else {
            alert(data.message || 'Failed to clear step cooldown');
        }
    } catch (err) {
        console.error('Error clearing step cooldown:', err);
        alert('Server error clearing step cooldown');
    } finally {
        if (btn) {
            btn.disabled = false;
            btn.innerHTML = '<i class="fa-solid fa-bolt"></i> Clear Cooldown';
        }
    }
}

function updateSoCooldownDisplay() {}
function saveSoUserCooldown() {}
function resetSoUserCooldown() {}

function openApproveModalFromStats(proofId, appName, coins, pkgName) {
    document.getElementById('soApproveTargetProofId').value = proofId;
    document.getElementById('soApproveTargetPkg').value = pkgName || '';
    const txt = document.getElementById('soApproveConfirmText');
    if (txt) {
        txt.innerHTML = `Are you sure you want to approve screenshot proof for <strong>${appName || 'Super Offer'}</strong>?<br><span style="color: #16a34a; font-weight: 700; margin-top: 6px; display: inline-block;">+${coins || 0} Coins</span> will be credited to the user wallet.`;
    }
    const modal = document.getElementById('soApproveConfirmModal');
    if (modal) modal.style.display = 'flex';
}

function closeSoApproveConfirmModal() {
    const modal = document.getElementById('soApproveConfirmModal');
    if (modal) modal.style.display = 'none';
}

async function executeSoProofApprove() {
    if (isSoActionProcessing) return;
    const proofId = document.getElementById('soApproveTargetProofId')?.value;
    const pkgName = document.getElementById('soApproveTargetPkg')?.value;
    if (!proofId) return;

    const btn = document.getElementById('btnSoConfirmApprove');
    isSoActionProcessing = true;
    if (btn) {
        btn.disabled = true;
        btn.innerHTML = '<i class="fa-solid fa-spinner fa-spin"></i> Approving...';
    }

    try {
        const res = await fetch(`/admin/super-offer/approve-proof/${encodeURIComponent(proofId)}`, {
            method: 'POST'
        });
        const data = await res.json();
        closeSoApproveConfirmModal();

        await loadUserSuperOfferData();
        if (pkgName) {
            openSoStatsModal(pkgName);
        }
    } catch (err) {
        console.error('Error approving proof:', err);
        alert('Error approving proof: ' + (err.message || 'Server error'));
    } finally {
        isSoActionProcessing = false;
        if (btn) {
            btn.disabled = false;
            btn.innerHTML = '<i class="fa-solid fa-check" style="margin-right: 4px;"></i> Confirm Approve';
        }
    }
}

function openRejectModalFromStats(proofId, appName, pkgName) {
    document.getElementById('soRejectTargetProofId').value = proofId;
    document.getElementById('soRejectTargetPkg').value = pkgName || '';
    const input = document.getElementById('soRejectManualReasonInput');
    if (input) input.value = '';
    const modal = document.getElementById('soRejectConfirmModal');
    if (modal) modal.style.display = 'flex';
}

function closeSoRejectConfirmModal() {
    const modal = document.getElementById('soRejectConfirmModal');
    if (modal) modal.style.display = 'none';
}

async function executeSoProofReject() {
    if (isSoActionProcessing) return;
    const proofId = document.getElementById('soRejectTargetProofId')?.value;
    const pkgName = document.getElementById('soRejectTargetPkg')?.value;
    const reason = document.getElementById('soRejectManualReasonInput')?.value.trim() || 'Screenshot not valid or unreadable';
    if (!proofId) return;

    const btn = document.getElementById('btnSoConfirmReject');
    isSoActionProcessing = true;
    if (btn) {
        btn.disabled = true;
        btn.innerHTML = '<i class="fa-solid fa-spinner fa-spin"></i> Rejecting...';
    }

    try {
        const res = await fetch(`/admin/super-offer/reject-proof/${encodeURIComponent(proofId)}`, {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({ reason })
        });
        const data = await res.json();
        closeSoRejectConfirmModal();

        await loadUserSuperOfferData();
        if (pkgName) {
            openSoStatsModal(pkgName);
        }
    } catch (err) {
        console.error('Error rejecting proof:', err);
        alert('Error rejecting proof: ' + (err.message || 'Server error'));
    } finally {
        isSoActionProcessing = false;
        if (btn) {
            btn.disabled = false;
            btn.innerHTML = '<i class="fa-solid fa-xmark" style="margin-right: 4px;"></i> Confirm Rejection';
        }
    }
}

async function clearSoCategory(category) {
    const effectiveUserId = currentUserData?.user?.userId || currentUserId;
    if (!effectiveUserId) {
        alert('Please search and select a user first');
        return;
    }

    const titles = {
        pending: 'ALL PENDING offers',
        completed: 'ALL COMPLETED offers',
        removed: 'ALL REMOVED offers',
        uninstalled: 'ALL UNINSTALLED apps',
        timeline: 'ALL activity history logs',
        all: 'ALL Super Offer records (pending, completed, removed, uninstalled & history)'
    };

    const targetTitle = titles[category] || 'records';
    let packageNames = [];
    if (typeof currentSuperOfferData !== 'undefined' && currentSuperOfferData) {
        if (category === 'pending' && Array.isArray(currentSuperOfferData.pendingApps)) {
            packageNames = currentSuperOfferData.pendingApps.map(a => a.packageName).filter(Boolean);
        } else if (category === 'completed' && Array.isArray(currentSuperOfferData.completedApps)) {
            packageNames = currentSuperOfferData.completedApps.map(a => a.packageName).filter(Boolean);
        } else if (category === 'removed' && Array.isArray(currentSuperOfferData.removedApps)) {
            packageNames = currentSuperOfferData.removedApps.map(a => a.packageName).filter(Boolean);
        } else if (category === 'uninstalled' && Array.isArray(currentSuperOfferData.uninstalledApps)) {
            packageNames = currentSuperOfferData.uninstalledApps.map(a => a.packageName).filter(Boolean);
        }
    }

    const confirmMsg = `Are you sure you want to clear ${targetTitle} for this user?\n\nNote: If 'Deduct Coins On Offer Remove' is enabled in settings, collected coins for these offers will be deducted from user balance.`;
    if (!confirm(confirmMsg)) return;

    try {
        const res = await fetch('/admin/user-super-offer-history/clear', {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({ userId: effectiveUserId, category, packageNames })
        });
        const json = await res.json();
        if (json.success) {
            alert(json.message || 'Cleared successfully');
            loadUserSuperOfferData();
        } else {
            alert(json.message || 'Failed to clear records');
        }
    } catch (err) {
        alert('Server error clearing records');
    }
}

async function deleteSoApp(packageName, appName = '', superOfferId = '') {
    const effectiveUserId = currentUserData?.user?.userId || currentUserId;
    if (!effectiveUserId || (!packageName && !superOfferId)) return;
    if (!confirm(`Are you sure you want to clear/remove Super Offer for "${appName || packageName}"?\n\nNote: If "Deduct Coins On Offer Remove" is enabled in settings, collected coins will be deducted from the user.`)) return;

    try {
        const res = await fetch('/admin/user-super-offer-history/delete-app', {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({ userId: effectiveUserId, packageName, appName, superOfferId, hardDelete: true })
        });
        const json = await res.json();
        if (json.success) {
            alert(json.message || 'Removed successfully');
            loadUserSuperOfferData();
        } else {
            alert(json.message || 'Failed to remove offer history');
        }
    } catch (err) {
        alert('Server error removing offer history');
    }
}

async function deleteSoHistoryItem(id) {
    if (!id) return;
    if (!confirm('Are you sure you want to delete this specific activity history record?')) return;

    try {
        const res = await fetch(`/admin/user-super-offer-history/delete/${id}`, {
            method: 'POST'
        });
        const json = await res.json();
        if (json.success) {
            loadUserSuperOfferData();
        } else {
            alert(json.message || 'Failed to delete record');
        }
    } catch (err) {
        alert('Server error deleting record');
    }
}

async function loadUserSuperOfferData() {
    if (!currentUserId) return;
    const startDate = document.getElementById('ua-start-date')?.value || '';
    const endDate = document.getElementById('ua-end-date')?.value || '';
    const status = document.getElementById('ua-so-status-filter')?.value || 'all';

    let url = `/admin/user-super-offer-history/${encodeURIComponent(currentUserId)}?status=${encodeURIComponent(status)}`;
    if (startDate) url += `&start=${encodeURIComponent(startDate)}`;
    if (endDate) url += `&end=${encodeURIComponent(endDate)}`;

    const tbodyPending = document.getElementById('ua-so-pending-tbody');
    const tbodyCompleted = document.getElementById('ua-so-completed-tbody');
    const tbodyRemoved = document.getElementById('ua-so-removed-tbody');
    const tbodyUninstalled = document.getElementById('ua-so-uninstalled-tbody');
    const tbodyTimeline = document.getElementById('ua-so-history-tbody');

    if (tbodyPending) tbodyPending.innerHTML = '<tr><td colspan="7" style="text-align: center; color: var(--muted); padding: 24px;">Loading pending offers...</td></tr>';
    if (tbodyCompleted) tbodyCompleted.innerHTML = '<tr><td colspan="7" style="text-align: center; color: var(--muted); padding: 24px;">Loading completed offers...</td></tr>';
    if (tbodyRemoved) tbodyRemoved.innerHTML = '<tr><td colspan="7" style="text-align: center; color: var(--muted); padding: 24px;">Loading removed offers...</td></tr>';
    if (tbodyUninstalled) tbodyUninstalled.innerHTML = '<tr><td colspan="7" style="text-align: center; color: var(--muted); padding: 24px;">Loading uninstalled apps...</td></tr>';
    if (tbodyTimeline) tbodyTimeline.innerHTML = '<tr><td colspan="9" style="text-align: center; color: var(--muted); padding: 24px;">Loading activity log...</td></tr>';

    try {
        const res = await fetch(url, {
            headers: {
                'Accept': 'application/json',
                'X-Requested-With': 'XMLHttpRequest'
            }
        });

        let json = null;
        const contentType = String(res.headers.get('content-type') || '').toLowerCase();
        if (contentType.includes('application/json')) {
            json = await res.json();
        } else {
            const text = await res.text();
            console.warn('Non-JSON response in loadUserSuperOfferData:', text);
            json = { success: false, message: res.status === 403 ? 'Access denied' : `HTTP ${res.status}` };
        }

        if (json.success) {
            currentSuperOfferData = json;
            const soRate = Number(json.conversionRate) > 0 ? Number(json.conversionRate) : getActiveConversionRate();
            const s = json.summary || {};
            const soTotalCoinsVal = Number(s.totalCoinsEarned) || 0;
            if (document.getElementById('ua-so-total-started')) document.getElementById('ua-so-total-started').innerText = s.totalStarted || 0;
            if (document.getElementById('ua-so-total-completed')) document.getElementById('ua-so-total-completed').innerText = s.totalCompleted || 0;
            if (document.getElementById('ua-so-total-pending')) document.getElementById('ua-so-total-pending').innerText = s.totalPending || 0;
            if (document.getElementById('ua-so-total-removed')) document.getElementById('ua-so-total-removed').innerText = s.totalRemoved || 0;
            if (document.getElementById('ua-so-total-uninstalled')) document.getElementById('ua-so-total-uninstalled').innerText = s.totalUninstalled || 0;
            if (document.getElementById('ua-so-total-coins')) {
                document.getElementById('ua-so-total-coins').innerHTML = `🪙 ${formatCoins(soTotalCoinsVal)} Coins <span style="font-size: 0.72em; font-weight: 700; color: #16a34a;">(${coinsToInr(soTotalCoinsVal, soRate)})</span>`;
            }

            const pendingApps = json.pendingApps || [];
            const completedApps = json.completedApps || [];
            const removedApps = json.removedApps || [];
            const uninstalledApps = json.uninstalledApps || [];
            const history = json.history || [];

            if (document.getElementById('so-count-pending')) document.getElementById('so-count-pending').innerText = pendingApps.length;
            if (document.getElementById('so-count-completed')) document.getElementById('so-count-completed').innerText = completedApps.length;
            if (document.getElementById('so-count-removed')) document.getElementById('so-count-removed').innerText = removedApps.length;
            if (document.getElementById('so-count-uninstalled')) document.getElementById('so-count-uninstalled').innerText = uninstalledApps.length;

            // 1. Render Pending Offers Table
            if (tbodyPending) {
                if (pendingApps.length === 0) {
                    tbodyPending.innerHTML = '<tr><td colspan="8" style="text-align: center; color: var(--muted); padding: 36px;">No pending offers for this user.</td></tr>';
                } else {
                    tbodyPending.innerHTML = pendingApps.map(a => {
                        const dateStr = a.lastActivityAt ? new Date(a.lastActivityAt).toLocaleString('en-IN') : '-';
                        const statusColor = a.status === 'rejected' ? '#dc2626' : '#d97706';
                        const statusBg = a.status === 'rejected' ? '#fee2e2' : '#fef3c7';

                        return `
                            <tr style="border-bottom: 1px solid var(--border); font-size: 12.5px;">
                                <td style="padding: 10px; font-weight: 700; color: #0f172a;">${a.appName || '-'}</td>
                                <td style="padding: 10px; font-family: monospace; font-size: 11px;">
                                    <span style="background: #eff6ff; border: 1px solid #bfdbfe; color: #1d4ed8; padding: 2.5px 7px; border-radius: 5px; font-weight: 700; display: inline-block;">
                                        ${a.superOfferId || '-'}
                                    </span>
                                </td>
                                <td style="padding: 10px; font-family: monospace; font-size: 11.5px; color: var(--muted);">${a.packageName || '-'}</td>
                                <td style="padding: 10px;">${getSoMethodBadge(a.method || a.configSnapshot?.activeMethod || 4)}</td>
                                <td style="padding: 10px;">
                                    <span style="background: ${statusBg}; color: ${statusColor}; padding: 3px 8px; border-radius: 6px; font-size: 11px; font-weight: 800; text-transform: uppercase;">
                                        ${(a.status || 'pending').replace('_', ' ')}
                                    </span>
                                </td>
                                <td style="padding: 10px; font-weight: 800; color: #b45309;">
                                    <div>🪙 ${formatCoins(a.totalCoinsEarned || 0)} <span style="font-size: 11.5px; font-weight: 600; color: #64748b;">/ ${formatCoins(a.totalOfferCoins || a.totalCoinsEarned || 0)}</span></div>
                                    <div style="font-size: 11px; font-weight: 700; color: #16a34a;">(${coinsToInr(a.totalCoinsEarned || 0, soRate)} / ${coinsToInr(a.totalOfferCoins || a.totalCoinsEarned || 0, soRate)})</div>
                                </td>
                                <td style="padding: 10px; color: var(--muted); font-size: 11.5px;">${dateStr}</td>
                                <td style="padding: 10px; text-align: right;">
                                    <div style="display: inline-flex; gap: 6px;">
                                        <button type="button" class="btn-primary-sm" onclick="openSoStatsModal('${a.packageName}', '${a.superOfferId || ''}')" style="padding: 5px 10px; font-size: 11.5px; font-weight: 700; border-radius: 6px; background: #2563eb; color: #ffffff; border: none; cursor: pointer;">
                                            🔍 View Stats
                                        </button>
                                        <button type="button" class="btn-danger-sm" onclick="deleteSoApp('${a.packageName}', '${(a.appName || '').replace(/'/g, "\\'")}', '${a.superOfferId || ''}')" style="padding: 5px 10px; font-size: 11.5px; font-weight: 700; border-radius: 6px; background: #ef4444; color: #ffffff; border: none; cursor: pointer;">
                                            🗑️ Clear
                                        </button>
                                    </div>
                                </td>
                            </tr>
                        `;
                    }).join('');
                }
            }

            // 2. Render Completed Offers Table
            if (tbodyCompleted) {
                if (completedApps.length === 0) {
                    tbodyCompleted.innerHTML = '<tr><td colspan="8" style="text-align: center; color: var(--muted); padding: 36px;">No completed offers for this user.</td></tr>';
                } else {
                    tbodyCompleted.innerHTML = completedApps.map(a => {
                        const dateStr = a.lastActivityAt ? new Date(a.lastActivityAt).toLocaleString('en-IN') : '-';
                        return `
                            <tr style="border-bottom: 1px solid var(--border); font-size: 12.5px;">
                                <td style="padding: 10px; font-weight: 700; color: #0f172a;">${a.appName || '-'}</td>
                                <td style="padding: 10px; font-family: monospace; font-size: 11px;">
                                    <span style="background: #f0fdf4; border: 1px solid #bbf7d0; color: #15803d; padding: 2.5px 7px; border-radius: 5px; font-weight: 700; display: inline-block;">
                                        ${a.superOfferId || '-'}
                                    </span>
                                </td>
                                <td style="padding: 10px; font-family: monospace; font-size: 11.5px; color: var(--muted);">${a.packageName || '-'}</td>
                                <td style="padding: 10px;">${getSoMethodBadge(a.method || a.configSnapshot?.activeMethod || 4)}</td>
                                <td style="padding: 10px;">
                                    <span style="background: #dcfce7; color: #15803d; padding: 3px 8px; border-radius: 6px; font-size: 11px; font-weight: 800; text-transform: uppercase;">
                                        COMPLETED
                                    </span>
                                </td>
                                <td style="padding: 10px; font-weight: 800; color: #15803d;">
                                    <div>🪙 ${formatCoins(a.totalOfferCoins || a.totalCoinsEarned || 0)} <span style="font-size: 11px; font-weight: 600; color: #64748b;">/ ${formatCoins(a.totalOfferCoins || a.totalCoinsEarned || 0)}</span></div>
                                    <div style="font-size: 11px; font-weight: 700; color: #16a34a;">(${coinsToInr(a.totalOfferCoins || a.totalCoinsEarned || 0, soRate)})</div>
                                </td>
                                <td style="padding: 10px; color: var(--muted); font-size: 11.5px;">${dateStr}</td>
                                <td style="padding: 10px; text-align: right;">
                                    <div style="display: inline-flex; gap: 6px;">
                                        <button type="button" class="btn-primary-sm" onclick="openSoStatsModal('${a.packageName}', '${a.superOfferId || ''}')" style="padding: 5px 10px; font-size: 11.5px; font-weight: 700; border-radius: 6px; background: #2563eb; color: #ffffff; border: none; cursor: pointer;">
                                            🔍 View Stats
                                        </button>
                                        <button type="button" class="btn-danger-sm" onclick="deleteSoApp('${a.packageName}', '${(a.appName || '').replace(/'/g, "\\'")}', '${a.superOfferId || ''}')" style="padding: 5px 10px; font-size: 11.5px; font-weight: 700; border-radius: 6px; background: #ef4444; color: #ffffff; border: none; cursor: pointer;">
                                            🗑️ Clear
                                        </button>
                                    </div>
                                </td>
                            </tr>
                        `;
                    }).join('');
                }
            }

            // 3. Render Removed Offers Table
            if (tbodyRemoved) {
                if (removedApps.length === 0) {
                    tbodyRemoved.innerHTML = '<tr><td colspan="8" style="text-align: center; color: var(--muted); padding: 36px;">No removed offers for this user.</td></tr>';
                } else {
                    tbodyRemoved.innerHTML = removedApps.map(a => {
                        const dateStr = a.lastActivityAt ? new Date(a.lastActivityAt).toLocaleString('en-IN') : '-';
                        return `
                            <tr style="border-bottom: 1px solid var(--border); font-size: 12.5px;">
                                <td style="padding: 10px; font-weight: 700; color: #0f172a;">${a.appName || '-'}</td>
                                <td style="padding: 10px; font-family: monospace; font-size: 11px;">
                                    <span style="background: #fef2f2; border: 1px solid #fecaca; color: #dc2626; padding: 2.5px 7px; border-radius: 5px; font-weight: 700; display: inline-block;">
                                        ${a.superOfferId || '-'}
                                    </span>
                                </td>
                                <td style="padding: 10px; font-family: monospace; font-size: 11.5px; color: var(--muted);">${a.packageName || '-'}</td>
                                <td style="padding: 10px;">${getSoMethodBadge(a.method || a.configSnapshot?.activeMethod || 4)}</td>
                                <td style="padding: 10px;">
                                    <span style="background: #fee2e2; color: #dc2626; padding: 3px 8px; border-radius: 6px; font-size: 11px; font-weight: 800; text-transform: uppercase;">
                                        REMOVED
                                    </span>
                                </td>
                                <td style="padding: 10px; font-weight: 800; color: #dc2626;">
                                    <div>🪙 ${formatCoins(a.totalCoinsEarned || 0)} <span style="font-size: 11px; font-weight: 600; color: #64748b;">/ ${formatCoins(a.totalOfferCoins || a.totalCoinsEarned || 0)}</span></div>
                                    <div style="font-size: 11px; font-weight: 700; color: #64748b;">(${coinsToInr(a.totalCoinsEarned || 0, soRate)} / ${coinsToInr(a.totalOfferCoins || a.totalCoinsEarned || 0, soRate)})</div>
                                </td>
                                <td style="padding: 10px; color: var(--muted); font-size: 11.5px;">${dateStr}</td>
                                <td style="padding: 10px; text-align: right;">
                                    <div style="display: inline-flex; gap: 6px;">
                                        <button type="button" class="btn-primary-sm" onclick="openSoStatsModal('${a.packageName}', '${a.superOfferId || ''}')" style="padding: 5px 10px; font-size: 11.5px; font-weight: 700; border-radius: 6px; background: #2563eb; color: #ffffff; border: none; cursor: pointer;">
                                            🔍 View Stats
                                        </button>
                                        <button type="button" class="btn-danger-sm" onclick="deleteSoApp('${a.packageName}', '${(a.appName || '').replace(/'/g, "\\'")}', '${a.superOfferId || ''}')" style="padding: 5px 10px; font-size: 11.5px; font-weight: 700; border-radius: 6px; background: #ef4444; color: #ffffff; border: none; cursor: pointer;">
                                            🗑️ Clear
                                        </button>
                                    </div>
                                </td>
                            </tr>
                        `;
                    }).join('');
                }
            }

            // 4. Render Uninstalled Apps Table
            if (tbodyUninstalled) {
                if (uninstalledApps.length === 0) {
                    tbodyUninstalled.innerHTML = '<tr><td colspan="8" style="text-align: center; color: var(--muted); padding: 36px;">No uninstalled apps for this user.</td></tr>';
                } else {
                    tbodyUninstalled.innerHTML = uninstalledApps.map(a => {
                        const dateStr = a.lastActivityAt ? new Date(a.lastActivityAt).toLocaleString('en-IN') : '-';
                        return `
                            <tr style="border-bottom: 1px solid var(--border); font-size: 12.5px;">
                                <td style="padding: 10px; font-weight: 700; color: #0f172a;">${a.appName || '-'}</td>
                                <td style="padding: 10px; font-family: monospace; font-size: 11px;">
                                    <span style="background: #f8fafc; border: 1px solid #e2e8f0; color: #64748b; padding: 2.5px 7px; border-radius: 5px; font-weight: 700; display: inline-block;">
                                        ${a.superOfferId || '-'}
                                    </span>
                                </td>
                                <td style="padding: 10px; font-family: monospace; font-size: 11.5px; color: var(--muted);">${a.packageName || '-'}</td>
                                <td style="padding: 10px;">${getSoMethodBadge(a.method || a.configSnapshot?.activeMethod || 4)}</td>
                                <td style="padding: 10px;">
                                    <span style="background: #fee2e2; color: #dc2626; border: 1px solid #fca5a5; padding: 3px 8px; border-radius: 6px; font-size: 11px; font-weight: 800; text-transform: uppercase;">
                                        UNINSTALLED
                                    </span>
                                </td>
                                <td style="padding: 10px; font-weight: 800; color: #dc2626;">
                                    <div>🪙 ${formatCoins(a.totalCoinsEarned || 0)} <span style="font-size: 11px; font-weight: 600; color: #64748b;">/ ${formatCoins(a.totalOfferCoins || a.totalCoinsEarned || 0)}</span></div>
                                    <div style="font-size: 11px; font-weight: 700; color: #64748b;">(${coinsToInr(a.totalCoinsEarned || 0, soRate)} / ${coinsToInr(a.totalOfferCoins || a.totalCoinsEarned || 0, soRate)})</div>
                                </td>
                                <td style="padding: 10px; color: var(--muted); font-size: 11.5px;">${dateStr}</td>
                                <td style="padding: 10px; text-align: right;">
                                    <div style="display: inline-flex; gap: 6px;">
                                        <button type="button" class="btn-primary-sm" onclick="openSoStatsModal('${a.packageName}', '${a.superOfferId || ''}')" style="padding: 5px 10px; font-size: 11.5px; font-weight: 700; border-radius: 6px; background: #2563eb; color: #ffffff; border: none; cursor: pointer;">
                                            🔍 View Stats
                                        </button>
                                        <button type="button" class="btn-danger-sm" onclick="deleteSoApp('${a.packageName}', '${(a.appName || '').replace(/'/g, "\\'")}', '${a.superOfferId || ''}')" style="padding: 5px 10px; font-size: 11.5px; font-weight: 700; border-radius: 6px; background: #ef4444; color: #ffffff; border: none; cursor: pointer;">
                                            🗑️ Clear
                                        </button>
                                    </div>
                                </td>
                            </tr>
                        `;
                    }).join('');
                }
            }

            // 5. Render Timeline Table
            if (tbodyTimeline) {
                if (history.length === 0) {
                    tbodyTimeline.innerHTML = '<tr><td colspan="11" style="text-align: center; color: var(--muted); padding: 36px;">No super offer records match this filter.</td></tr>';
                    return;
                }

                tbodyTimeline.innerHTML = history.map(h => {
                    const statusColor = (h.status === 'completed' || h.status === 'approved') ? '#15803d' :
                                        (h.status === 'rejected' || h.status === 'removed' || h.status === 'uninstalled') ? '#dc2626' : '#d97706';

                    const statusBg = (h.status === 'completed' || h.status === 'approved') ? '#dcfce7' :
                                     (h.status === 'rejected' || h.status === 'removed' || h.status === 'uninstalled') ? '#fee2e2' : '#fef3c7';
                    const dateStr = h.createdAt ? new Date(h.createdAt).toLocaleString('en-IN') : '-';

                    let coinsHtml = '-';
                    if (h.coins) {
                        const isNeg = Number(h.coins) < 0;
                        const absHCoins = Math.abs(Number(h.coins) || 0);
                        coinsHtml = `<span style="font-weight: 800; color: ${isNeg ? '#dc2626' : '#b45309'};">🪙 ${isNeg ? '-' : ''}${formatCoins(absHCoins)} (${isNeg ? '-' : ''}${coinsToInr(absHCoins, soRate)})</span>`;
                    }
                    const refundGemsMatch = h.rejectionReason && h.rejectionReason.match(/(\d+)\s*gems?\s*refunded/i);
                    const gemsVal = h.gems || (refundGemsMatch ? refundGemsMatch[1] : 0);
                    if (gemsVal) {
                        coinsHtml += `<div style="margin-top: 3px;"><span style="background: #f3e8ff; color: #9333ea; border: 1px solid #d8b4fe; padding: 2px 6px; border-radius: 4px; font-size: 11px; font-weight: 800; display: inline-block;">💎 +${gemsVal} Gems</span></div>`;
                    }

                    return `
                        <tr style="border-bottom: 1px solid var(--border); font-size: 12.5px;">
                            <td style="padding: 10px; font-weight: 700;">${h.appName || '-'}</td>
                            <td style="padding: 10px; font-family: monospace; font-size: 11px;">
                                <span style="background: #f1f5f9; border: 1px solid #cbd5e1; color: #334155; padding: 2.5px 7px; border-radius: 5px; font-weight: 700; display: inline-block;">
                                    ${h.superOfferId || '-'}
                                </span>
                            </td>
                            <td style="padding: 10px; font-family: monospace; font-size: 11.5px; color: var(--muted);">${h.packageName || '-'}</td>
                            <td style="padding: 10px;">${getSoMethodBadge(h.method)}</td>
                            <td style="padding: 10px;">
                                <strong>${h.stepName || 'Step ' + (h.stepNumber || 1)}</strong>
                                <span style="font-size: 11px; color: var(--muted); display: block;">Type: ${h.stepType || 'install'}</span>
                            </td>
                            <td style="padding: 10px;">
                                <span style="background: ${statusBg}; color: ${statusColor}; padding: 3px 8px; border-radius: 6px; font-size: 11px; font-weight: 800; text-transform: uppercase;">
                                    ${h.status}
                                </span>
                                ${h.rejectionReason ? `<span style="display: block; font-size: 10.5px; color: #dc2626; margin-top: 2px;">${h.rejectionReason}</span>` : ''}
                            </td>
                            <td style="padding: 10px;">${coinsHtml}</td>
                            <td style="padding: 10px; color: var(--muted);">${h.usageMinutes ? `${h.usageMinutes} mins` : '-'}</td>
                            <td style="padding: 10px;">
                                ${h.proofImageUrl ? `<a href="${h.proofImageUrl}" target="_blank" style="color: #2563eb; font-weight: 700; text-decoration: underline;">View Proof</a>` : '-'}
                            </td>
                            <td style="padding: 10px; color: var(--muted); font-size: 11.5px;">${dateStr}</td>
                            <td style="padding: 10px; text-align: right;">
                                <button type="button" onclick="deleteSoHistoryItem('${h._id}')" style="padding: 4px 8px; font-size: 11px; font-weight: 700; border-radius: 6px; background: #fee2e2; color: #dc2626; border: 1px solid #fca5a5; cursor: pointer;">
                                    🗑️ Delete
                                </button>
                            </td>
                        </tr>
                    `;
                }).join('');
            }
        }
    } catch (err) {
        if (tbodyPending) tbodyPending.innerHTML = '<tr><td colspan="7" style="text-align: center; color: #dc2626; padding: 24px;">Failed to load Super Offer data</td></tr>';
    }
}
const loadUserSuperOfferDetails = loadUserSuperOfferData;

async function applyDateFilter() {
    if (!currentUserId) return;
    loadUserSuperOfferData();

    const startDate = document.getElementById('ua-start-date')?.value || '';
    const endDate = document.getElementById('ua-end-date')?.value || '';

    if (!startDate && !endDate) {
        // No filter, reload all data
        const url = `/get-user-data?app=${encodeURIComponent(currentApp)}&${currentLookupType === 'email' ? 'email' : 'userId'}=${encodeURIComponent(currentUserId)}`;
        loadFilteredData(url);
        return;
    }

    showLoading(true);

    try {
        let url = `/get-user-data?app=${encodeURIComponent(currentApp)}&${currentLookupType === 'email' ? 'email' : 'userId'}=${encodeURIComponent(currentUserId)}`;
        if (startDate) url += `&startDate=${encodeURIComponent(startDate)}`;
        if (endDate) url += `&endDate=${encodeURIComponent(endDate)}`;

        await loadFilteredData(url);
    } catch (err) {
        showAlert(err.message || 'Failed to load data');
    } finally {
        showLoading(false);
    }
}

async function loadFilteredData(url) {
    const res = await fetch(url, {
        headers: {
            'Accept': 'application/json',
            'X-Requested-With': 'XMLHttpRequest'
        }
    });

    let json = null;
    const contentType = String(res.headers.get('content-type') || '').toLowerCase();
    if (contentType.includes('application/json')) {
        json = await res.json();
    } else {
        const text = await res.text();
        throw new Error(res.status === 403 ? 'Access denied: missing permission' : (text || `HTTP error ${res.status}`));
    }

    if (!res.ok || !json.success) {
        throw new Error(json.message || 'Failed to load data');
    }

    currentUserData = json;
    renderUserDetail(json);
}

function clearDateFilter() {
    document.getElementById('ua-start-date').value = '';
    document.getElementById('ua-end-date').value = '';
    applyDateFilter();
}

function showLoading(show) {
    const overlay = document.getElementById('loadingOverlay');
    if (overlay) {
        overlay.style.display = show ? 'flex' : 'none';
    }
}

function showAlert(message) {
    const modal = document.getElementById('alert-modal');
    const messageEl = modal?.querySelector('.alert-message');
    const okBtn = document.getElementById('alert-ok');

    if (messageEl) messageEl.textContent = message;
    if (modal) modal.style.display = 'flex';

    const closeModal = () => {
        if (modal) modal.style.display = 'none';
        okBtn?.removeEventListener('click', closeModal);
    };

    okBtn?.addEventListener('click', closeModal);
}

function openDirectoryUserFromRow(button) {
    const userId = button?.dataset?.userid || '';
    if (!userId) return;
    openUserDetail(userId);
}

async function handleUaPayoutBlock(block) {
    if (!currentApp || !currentUserId) {
        showAlert('No user selected');
        return;
    }

    const reasonInput = document.getElementById('ua-payout-block-reason');
    const reason = String(reasonInput?.value || '').trim();

    if (block && !reason) {
        showAlert('Reason is required when blocking payouts');
        return;
    }

    showLoading(true);

    try {
        const res = await fetch('/block-payout', {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({
                userId: currentUserId,
                email: document.getElementById('ua-profile-email')?.textContent || '',
                selectedApp: currentApp,
                reason: reason,
                block: !!block,
            }),
        });

        const json = await res.json();
        if (!res.ok || !json.success) {
            throw new Error(json.message || 'Failed to update payout block status');
        }

        showAlert(json.message || `Payouts ${block ? 'blocked' : 'unblocked'} successfully`);
        if (reasonInput && !block) reasonInput.value = '';

        const url = `/get-user-data?app=${encodeURIComponent(currentApp)}&userId=${encodeURIComponent(currentUserId)}`;
        await loadFilteredData(url);
    } catch (err) {
        showAlert(err.message || 'Failed to update payout block status');
    } finally {
        showLoading(false);
    }
}

function openDirectoryUserFromRow(button) {
    const selectedApp = String(document.getElementById('appSelect')?.value || '').trim();
    if (!button) return;

    const rawEmail = decodeURIComponent(String(button.dataset.email || '')).trim();
    const rawUserId = decodeURIComponent(String(button.dataset.userId || button.dataset.userid || '')).trim();

    const isValidEmail = rawEmail && rawEmail.includes('@') && !rawEmail.toLowerCase().includes('no email');

    if (rawUserId) {
        openUserDetail(rawUserId, 'userId');
    } else if (isValidEmail) {
        openUserDetail(rawEmail, 'email');
    } else {
        showAlert('❌ User identifier not found');
    }
}

function renderDailyChallengeTasks(dailyChallenge) {
    const headerStatusEl = document.getElementById('ua-dc-header-status');
    const containerEl = document.getElementById('ua-dc-container');
    if (!containerEl) return;

    if (!dailyChallenge || !dailyChallenge.config) {
        if (headerStatusEl) headerStatusEl.innerHTML = '<span style="color: var(--muted);">Disabled</span>';
        containerEl.innerHTML = '<div style="text-align: center; color: var(--muted); padding: 16px;">Daily Challenge configuration not found or disabled.</div>';
        return;
    }

    const config = dailyChallenge.config || {};
    const todayData = dailyChallenge.today || null;
    const history = Array.isArray(dailyChallenge.history) ? dailyChallenge.history : [];
    const activeTasks = (config.tasks || []).filter(t => t.isActive !== false);
    const rewardCoins = Number(config.rewardCoins) || 500;
    const rawProgress = todayData?.taskProgress || {};

    // Count completed tasks
    let completedTasks = 0;
    const taskRowsHtml = activeTasks.map(task => {
        const currentCount = Number(rawProgress[task.taskType] || (rawProgress.get ? rawProgress.get(task.taskType) : 0)) || 0;
        const targetCount = Number(task.targetCount) || 1;
        const isTaskDone = currentCount >= targetCount;
        if (isTaskDone) completedTasks++;
        const pct = Math.min(100, Math.round((currentCount / targetCount) * 100));

        return `
            <tr>
                <td style="font-weight: 600; color: #0f172a;">
                    <div style="display: flex; align-items: center; gap: 8px;">
                        <span style="font-size: 15px;">${isTaskDone ? '✅' : '⏳'}</span>
                        <div>
                            <div>${escapeHtml(task.title || task.taskType)}</div>
                            <span style="font-size: 11px; color: var(--muted); font-weight: 500;">Type: <code>${escapeHtml(task.taskType)}</code></span>
                        </div>
                    </div>
                </td>
                <td style="text-align: center; font-weight: 700;">
                    ${currentCount} / ${targetCount}
                </td>
                <td style="width: 140px;">
                    <div style="display: flex; align-items: center; gap: 8px;">
                        <div style="flex: 1; background: #e2e8f0; height: 6px; border-radius: 3px; overflow: hidden;">
                            <div style="width: ${pct}%; background: ${isTaskDone ? '#10b981' : '#6366f1'}; height: 100%;"></div>
                        </div>
                        <span style="font-size: 11px; font-weight: 700; color: ${isTaskDone ? '#10b981' : '#6366f1'};">${pct}%</span>
                    </div>
                </td>
                <td style="text-align: center;">
                    <span class="ua-status-chip ${isTaskDone ? 'ok' : 'pending'}">${isTaskDone ? 'Completed' : 'In Progress'}</span>
                </td>
            </tr>
        `;
    }).join('');

    const isAllDone = activeTasks.length > 0 && completedTasks >= activeTasks.length;
    const isClaimed = !!todayData?.claimedReward;

    // Header status badge
    if (headerStatusEl) {
        if (isClaimed) {
            headerStatusEl.innerHTML = `<span class="ua-status-chip ok"><i class="fa-solid fa-check-double"></i> Claimed (+${formatCoins(rewardCoins)} Coins / ${coinsToInr(rewardCoins)})</span>`;
        } else if (isAllDone) {
            headerStatusEl.innerHTML = `<span class="ua-status-chip" style="background: #fef3c7; color: #d97706; border: 1px solid #fde68a;"><i class="fa-solid fa-award"></i> 100% Done (Unclaimed)</span>`;
        } else {
            headerStatusEl.innerHTML = `<span class="ua-status-chip pending">${completedTasks}/${activeTasks.length} Tasks Done</span>`;
        }
    }

    containerEl.innerHTML = `
        <div style="display: grid; grid-template-columns: repeat(auto-fit, minmax(160px, 1fr)); gap: 12px; margin-bottom: 16px;">
            <div style="background: #f8fafc; border: 1px solid #e2e8f0; padding: 12px; border-radius: 8px;">
                <div style="font-size: 11px; font-weight: 700; color: var(--muted); text-transform: uppercase;">Today's Date</div>
                <div style="font-size: 14px; font-weight: 800; color: #0f172a;">${escapeHtml(dailyChallenge.todayDateStr || 'Today')}</div>
            </div>
            <div style="background: #f8fafc; border: 1px solid #e2e8f0; padding: 12px; border-radius: 8px;">
                <div style="font-size: 11px; font-weight: 700; color: var(--muted); text-transform: uppercase;">Tasks Progress</div>
                <div style="font-size: 14px; font-weight: 800; color: #6366f1;">${completedTasks} of ${activeTasks.length} Completed</div>
            </div>
            <div style="background: #f8fafc; border: 1px solid #e2e8f0; padding: 12px; border-radius: 8px;">
                <div style="font-size: 11px; font-weight: 700; color: var(--muted); text-transform: uppercase;">Reward Status</div>
                <div style="font-size: 14px; font-weight: 800; color: ${isClaimed ? '#10b981' : isAllDone ? '#d97706' : '#64748B'};">
                    ${isClaimed ? `Claimed (+${formatCoins(rewardCoins)} Coins / ${coinsToInr(rewardCoins)})` : isAllDone ? `Ready to Claim (+${formatCoins(rewardCoins)} Coins / ${coinsToInr(rewardCoins)})` : 'Incomplete'}
                </div>
            </div>
            <div style="background: #f8fafc; border: 1px solid #e2e8f0; padding: 12px; border-radius: 8px; display: flex; flex-direction: column; justify-content: center; align-items: flex-start; gap: 6px;">
                <div style="font-size: 11px; font-weight: 700; color: #475569; text-transform: uppercase;">Admin Actions</div>
                <div style="display: flex; gap: 6px; flex-wrap: wrap;">
                    <button onclick="markCompleteUserDailyChallenge('${escapeHtml(currentUserId)}')" class="btn btn-sm" style="font-size: 11.5px; font-weight: 700; padding: 4px 9px; border-radius: 6px; background: #10b981; color: #ffffff; border: none; cursor: pointer;">
                        <i class="fa-solid fa-bolt"></i> Mark Complete & Award Coins
                    </button>
                    <button onclick="resetUserDailyChallenge('${escapeHtml(currentUserId)}')" class="btn btn-sm" style="font-size: 11.5px; font-weight: 700; padding: 4px 9px; border-radius: 6px; background: #e11d48; color: #ffffff; border: none; cursor: pointer;">
                        <i class="fa-solid fa-rotate-left"></i> Reset
                    </button>
                </div>
            </div>
        </div>

        <div style="overflow-x: auto;">
            <table class="ua-details-table" style="margin-bottom: 0;">
                <thead>
                    <tr style="background: #f1f5f9;">
                        <th style="padding: 8px 12px; text-align: left; font-size: 11px; font-weight: 800; color: #475569; text-transform: uppercase;">Task</th>
                        <th style="padding: 8px 12px; text-align: center; font-size: 11px; font-weight: 800; color: #475569; text-transform: uppercase;">Target</th>
                        <th style="padding: 8px 12px; text-align: left; font-size: 11px; font-weight: 800; color: #475569; text-transform: uppercase;">Progress</th>
                        <th style="padding: 8px 12px; text-align: center; font-size: 11px; font-weight: 800; color: #475569; text-transform: uppercase;">Status</th>
                    </tr>
                </thead>
                <tbody>
                    ${taskRowsHtml || '<tr><td colspan="4" style="text-align: center; color: var(--muted); padding: 12px;">No active tasks</td></tr>'}
                </tbody>
            </table>
        </div>

        ${history.length > 0 ? `
            <div style="margin-top: 16px;">
                <div style="font-size: 12px; font-weight: 800; color: #475569; text-transform: uppercase; margin-bottom: 8px;">Recent Days Challenge History</div>
                <div style="display: flex; gap: 8px; flex-wrap: wrap;">
                    ${history.map(h => `
                        <div style="background: #f8fafc; border: 1px solid #e2e8f0; padding: 6px 10px; border-radius: 6px; font-size: 11px;">
                            <span style="font-weight: 700; color: #0f172a;">${escapeHtml(h.dateStr)}:</span> 
                            <span style="color: ${h.claimedReward ? '#10b981' : '#64748b'}; font-weight: 700;">${h.claimedReward ? `✓ Claimed (+${h.rewardCoinsEarned || rewardCoins})` : 'Incomplete'}</span>
                        </div>
                    `).join('')}
                </div>
            </div>
        ` : ''}
    `;
}

function renderRedeemCheckPresets(redeemCheckStatus) {
    const headerEl = document.getElementById('ua-rc-header-status');
    const containerEl = document.getElementById('ua-redeem-presets-container');
    if (!containerEl) return;

    if (!redeemCheckStatus || !Array.isArray(redeemCheckStatus.items)) {
        if (headerEl) headerEl.innerHTML = '<span style="color: var(--muted);">Unavailable</span>';
        containerEl.innerHTML = '<div style="text-align: center; color: var(--muted); padding: 16px;">Redeem Check preset status unavailable.</div>';
        return;
    }

    const isGlobalEnabled = Boolean(redeemCheckStatus.enabled);
    if (headerEl) {
        headerEl.innerHTML = isGlobalEnabled
            ? `<span class="ua-status-chip ok"><i class="fa-solid fa-shield-check"></i> Redeem Check Active (${escapeHtml(redeemCheckStatus.todayDateStr || 'Today')})</span>`
            : `<span class="ua-status-chip pending">Redeem Check Disabled Globally</span>`;
    }

    const rowsHtml = redeemCheckStatus.items.map(item => {
        const count = Number(item.currentCount) || 0;
        const minCount = Math.max(1, Number(item.minCount) || 1);
        const ruleActive = Boolean(item.ruleEnabled);
        const isEligible = !ruleActive || count >= minCount;
        const remaining = Math.max(0, minCount - count);

        const ruleBadge = ruleActive
            ? `<span class="ua-status-chip" style="background: #eef2ff; color: #4338ca; border: 1px solid #c7d2fe;">Active • Min ${minCount}</span>`
            : `<span style="font-size: 11px; color: #94a3b8; font-weight: 600;">Not in Active Checklist</span>`;

        const statusBadge = !ruleActive
            ? `<span style="font-size: 11.5px; color: #64748b; font-weight: 600;">Optional</span>`
            : (isEligible
                ? `<span class="ua-status-chip ok">Eligible (${count}/${minCount})</span>`
                : `<span class="ua-status-chip" style="background: #fee2e2; color: #b91c1c; border: 1px solid #fca5a5;">${remaining} Remaining</span>`);

        return `
            <tr>
                <td style="font-weight: 600; color: #0f172a;">
                    <div>${escapeHtml(item.taskName || item.taskKey)}</div>
                    <code style="font-size: 11px; color: #64748b;">${escapeHtml(item.taskKey)}</code>
                </td>
                <td>${ruleBadge}</td>
                <td>
                    <input type="number" min="0"
                        class="ua-edit-input ua-redeem-preset-input"
                        data-preset-key="${escapeHtml(item.taskKey)}"
                        data-original="${count}"
                        value="${count}"
                        style="width: 100px; display: inline-block; font-weight: 700;" />
                </td>
                <td style="text-align: center;">${statusBadge}</td>
            </tr>
        `;
    }).join('');

    containerEl.innerHTML = `
        <div style="overflow-x: auto;">
            <table class="ua-details-table" style="margin-bottom: 0;">
                <thead>
                    <tr style="background: #f1f5f9;">
                        <th style="padding: 8px 12px; text-align: left; font-size: 11px; font-weight: 800; color: #475569; text-transform: uppercase;">App Task Preset</th>
                        <th style="padding: 8px 12px; text-align: left; font-size: 11px; font-weight: 800; color: #475569; text-transform: uppercase;">Wallet Rule</th>
                        <th style="padding: 8px 12px; text-align: left; font-size: 11px; font-weight: 800; color: #475569; text-transform: uppercase;">Today's Progress</th>
                        <th style="padding: 8px 12px; text-align: center; font-size: 11px; font-weight: 800; color: #475569; text-transform: uppercase;">Redeem Status</th>
                    </tr>
                </thead>
                <tbody>
                    ${rowsHtml}
                </tbody>
            </table>
        </div>
    `;
}

async function markCompleteUserDailyChallenge(userId) {
    if (!userId) return;
    if (!confirm(`Are you sure you want to mark today's Daily Challenge as 100% COMPLETED and award reward coins to User ID: ${userId}?`)) {
        return;
    }
    try {
        const response = await fetch('/admin/daily-challenge/force-complete-user', {
            method: 'POST',
            headers: {
                'Content-Type': 'application/json',
                'Accept': 'application/json'
            },
            body: JSON.stringify({ userId: userId })
        });
        const data = await response.json();
        if (data.success) {
            if (typeof toastr !== 'undefined') toastr.success(data.message);
            else alert(data.message);
            if (typeof fetchUserActivity === 'function') {
                fetchUserActivity();
            }
        } else {
            if (typeof toastr !== 'undefined') toastr.error(data.message);
            else alert(data.message);
        }
    } catch (err) {
        console.error('Error force completing daily challenge:', err);
        alert('Failed to force complete challenge: ' + err.message);
    }
}

async function resetUserDailyChallenge(userId) {
    if (!userId) return;
    if (!confirm(`Are you sure you want to reset Daily Challenge progress for User ID: ${userId}? This will reset today's tasks back to 0 so the user can play again.`)) {
        return;
    }
    try {
        const response = await fetch('/admin/daily-challenge/reset-user-progress', {
            method: 'POST',
            headers: {
                'Content-Type': 'application/json',
                'Accept': 'application/json'
            },
            body: JSON.stringify({ userId: userId })
        });
        const data = await response.json();
        if (data.success) {
            if (typeof toastr !== 'undefined') toastr.success(data.message);
            else alert(data.message);
            if (typeof fetchUserActivity === 'function') {
                fetchUserActivity();
            }
        } else {
            if (typeof toastr !== 'undefined') toastr.error(data.message);
            else alert(data.message);
        }
    } catch (err) {
        console.error('Error resetting daily challenge:', err);
        alert('Failed to reset daily challenge: ' + err.message);
    }
}

// Quick edit Referred By directly from Profile Summary card
async function editReferredByDirectly() {
    const effectiveUserId = currentUserData?.user?.userId || currentUserId;
    if (!effectiveUserId) {
        showAlert('No user selected');
        return;
    }
    const currentRef = currentUserData?.user?.referredBy || '';
    const promptVal = (currentRef && currentRef !== 'None' && currentRef !== '-') ? currentRef : '';
    const newRef = prompt('Enter Referrer for this user:\n(Can be Referral Code, User ID, or Direct Code)\nLeave empty to clear:', promptVal);
    if (newRef === null) return; // user cancelled

    showLoading(true);
    try {
        const appVal = String(document.getElementById('appSelect')?.value || currentApp || 'Game Dost').trim();
        const res = await fetch('/api/update-user-data', {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({
                app: appVal,
                userId: effectiveUserId,
                updates: {
                    referredBy: newRef.trim()
                }
            })
        });
        const data = await res.json();
        if (data.success) {
            showAlert('✅ Referred By updated successfully!');
            if (currentUserData?.user?.userId) {
                openUserDetail(currentUserData.user.userId, 'userId');
            } else {
                openUserDetail(effectiveUserId, currentLookupType || 'userId');
            }
        } else {
            showAlert('❌ Error: ' + (data.message || 'Failed to update'));
        }
    } catch (e) {
        showAlert('❌ Error: ' + e.message);
    } finally {
        showLoading(false);
    }
}

document.addEventListener('DOMContentLoaded', () => {
    initUserActivity();
});