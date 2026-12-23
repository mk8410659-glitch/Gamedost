function handlePayoutInlineUserSearch() {
    const inputEl = document.getElementById('payout-user-search-input');
    const query = String(inputEl?.value || '').trim();
    const selectedApp = String(document.getElementById('appSelect')?.value || '').trim();

    if (!selectedApp) {
        if (typeof showAlert === 'function') showAlert('Please select app first');
        else alert('Please select app first');
        return;
    }

    if (!query) {
        if (typeof showAlert === 'function') showAlert('Please enter User Email, User ID, or Referral Code');
        else alert('Please enter User Email, User ID, or Referral Code');
        return;
    }

    if (typeof openUserProfile === 'function') {
        openUserProfile(query, selectedApp, 'auto');
    }
}

function escapePayoutHtml(value) {
    return String(value || '')
        .replace(/&/g, '&amp;')
        .replace(/</g, '&lt;')
        .replace(/>/g, '&gt;')
        .replace(/"/g, '&quot;');
}

function formatPayoutNumber(value, digits = 0) {
    return new Intl.NumberFormat('en-IN', {
        maximumFractionDigits: digits,
        minimumFractionDigits: digits,
    }).format(Number(value) || 0);
}

function formatPayoutDate(value) {
    if (!value) return 'N/A';
    const date = new Date(value);
    if (Number.isNaN(date.getTime())) return 'N/A';
    return date.toLocaleString('en-IN');
}

const PAYOUT_COUNTRY_NAMES = {
    GLOBAL: 'Global',
    IN: 'India', US: 'United States', PK: 'Pakistan', BD: 'Bangladesh',
    NP: 'Nepal', LK: 'Sri Lanka', GB: 'United Kingdom', CA: 'Canada',
    AU: 'Australia', AE: 'UAE', SA: 'Saudi Arabia', ZA: 'South Africa',
    MY: 'Malaysia', SG: 'Singapore', ID: 'Indonesia', PH: 'Philippines',
    VN: 'Vietnam', TH: 'Thailand', DE: 'Germany', FR: 'France',
    BR: 'Brazil', MX: 'Mexico', RU: 'Russia', TR: 'Turkey',
    EG: 'Egypt', NG: 'Nigeria', GH: 'Ghana', KE: 'Kenya',
    AF: 'Afghanistan', DZ: 'Algeria', AR: 'Argentina', BE: 'Belgium',
    CN: 'China', CO: 'Colombia', DK: 'Denmark', IQ: 'Iraq',
    IE: 'Ireland', IL: 'Israel', IT: 'Italy', JP: 'Japan',
    NZ: 'New Zealand', NL: 'Netherlands', NO: 'Norway', PL: 'Poland',
    PT: 'Portugal', SE: 'Sweden', CH: 'Switzerland', UA: 'Ukraine',
    ES: 'Spain', QA: 'Qatar', OM: 'Oman', KW: 'Kuwait',
    BH: 'Bahrain', KR: 'South Korea', HK: 'Hong Kong', TW: 'Taiwan',
    AT: 'Austria', FI: 'Finland', GR: 'Greece', HU: 'Hungary',
    RO: 'Romania', MA: 'Morocco'
};

let _regionDisplayNames = null;
try {
    if (typeof Intl !== 'undefined' && typeof Intl.DisplayNames === 'function') {
        _regionDisplayNames = new Intl.DisplayNames(['en'], { type: 'region' });
    }
} catch (_) {}

function getPayoutCountryCode(item) {
    const raw = String(
        item?.country ||
        item?.methodData?.country ||
        item?.userCountry ||
        ''
    ).trim().toUpperCase();
    if (!raw || raw === 'UNKNOWN' || raw === 'NULL' || raw === 'UNDEFINED') return '';
    if (raw === 'INDIA' || raw === 'IND') return 'IN';
    return raw;
}

function getPayoutCountryFlag(code) {
    const upper = String(code || '').trim().toUpperCase();
    if (!upper) return '🌐';
    if (upper === 'GLOBAL') return '🌍';
    if (/^[A-Z]{2}$/.test(upper)) {
        return String.fromCodePoint(127397 + upper.charCodeAt(0), 127397 + upper.charCodeAt(1));
    }
    return '🌐';
}

function getPayoutCountryLabel(code) {
    const upper = String(code || '').trim().toUpperCase();
    if (!upper) return 'N/A';
    let name = PAYOUT_COUNTRY_NAMES[upper] || '';
    if (!name && _regionDisplayNames && /^[A-Z]{2}$/.test(upper)) {
        try { name = _regionDisplayNames.of(upper) || ''; } catch (_) {}
    }
    const flag = getPayoutCountryFlag(upper);
    return name && name.toUpperCase() !== upper
        ? `${flag} ${name} (${upper})`
        : `${flag} ${upper}`;
}

function renderCountryFilterOptions(list) {
    const selectEl = document.getElementById('payout-country-filter');
    if (!selectEl) return;

    const currentVal = selectEl.value || 'all';
    const counts = {};
    (Array.isArray(list) ? list : []).forEach((item) => {
        const code = getPayoutCountryCode(item) || 'UNKNOWN';
        counts[code] = (counts[code] || 0) + 1;
    });

    const codes = Object.keys(counts).sort((a, b) => {
        if (a === 'UNKNOWN') return 1;
        if (b === 'UNKNOWN') return -1;
        return counts[b] - counts[a] || a.localeCompare(b);
    });

    let html = `<option value="all">🌍 All Countries (${(list || []).length})</option>`;
    codes.forEach((code) => {
        const label = code === 'UNKNOWN' ? '🌐 Unknown' : getPayoutCountryLabel(code);
        const isSelected = currentVal === code ? 'selected' : '';
        html += `<option value="${escapePayoutHtml(code)}" ${isSelected}>${escapePayoutHtml(label)} — ${counts[code]}</option>`;
    });

    selectEl.innerHTML = html;
    if (currentVal !== 'all' && !counts[currentVal]) {
        selectEl.value = 'all';
    }
}

function renderAmountFilterOptions(list) {
    const selectEl = document.getElementById('payout-amount-filter');
    if (!selectEl) return;

    const currentVal = selectEl.value || 'all';
    const counts = {};
    (Array.isArray(list) ? list : []).forEach((item) => {
        const amt = Number(item.amount);
        if (Number.isFinite(amt)) {
            counts[amt] = (counts[amt] || 0) + 1;
        }
    });

    const amounts = Object.keys(counts).map(Number).sort((a, b) => a - b);

    let html = `<option value="all">💰 All Amounts (${(list || []).length})</option>`;
    amounts.forEach((amt) => {
        const isSelected = String(currentVal) === String(amt) ? 'selected' : '';
        html += `<option value="${amt}" ${isSelected}>₹${formatPayoutNumber(amt, amt % 1 !== 0 ? 2 : 0)} — (${counts[amt]})</option>`;
    });

    selectEl.innerHTML = html;
    if (currentVal !== 'all' && counts[Number(currentVal)] !== undefined) {
        selectEl.value = currentVal;
    } else {
        selectEl.value = 'all';
    }
}

function methodDataAsText(data) {
    if (!data || typeof data !== 'object') return '{}';
    try {
        return JSON.stringify(data, null, 2);
    } catch {
        return '{}';
    }
}

function setPendingCardBusy(card, isBusy) {
    if (!card) return;
    card.classList.toggle('is-processing', !!isBusy);
    const buttons = card.querySelectorAll('.pending-action-btn');
    buttons.forEach((btn) => {
        btn.disabled = !!isBusy;
    });
}

async function callHandlePayoutAction(card, action, extraPayload = {}) {
    const selectedApp = String(document.getElementById('appSelect')?.value || '').trim();
    const orderId = String(card?.dataset.orderId || '').trim();
    const userId = String(card?.dataset.userId || '').trim();

    if (!selectedApp) throw new Error('Please select app first');
    if (!orderId) throw new Error('Invalid payout order id');

    const payload = {
        userId,
        orderId,
        action,
        app: selectedApp,
        ...extraPayload,
    };

    const res = await fetch('/handle-payout', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(payload),
    });

    let json = {};
    try {
        json = await res.json();
    } catch (_) {
        json = {};
    }

    const message = String(json?.message || '').trim() || 'Request processed';

    if (action === 'proceed' && res.status === 202) {
        return { ok: true, pending: true, message };
    }

    if (!res.ok || json.success === false) {
        throw new Error(message);
    }

    return { ok: true, pending: false, message };
}

window.allPendingPayoutRequests = [];

async function loadPendingPayoutRequests() {
    const selectedApp = String(document.getElementById('appSelect')?.value || '').trim();
    const listEl = document.getElementById('pending-payout-list');
    const countEl = document.getElementById('pending-count');

    if (!selectedApp) {
        listEl.innerHTML = '<div class="pending-payout-empty">Please select app first.</div>';
        if (countEl) countEl.textContent = '0';
        return;
    }

    listEl.innerHTML = '<div class="pending-payout-empty">Loading pending payout requests...</div>';

    try {
        const res = await fetch('/pending-payout-requests', {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({ selectedApp }),
        });
        const json = await res.json();

        if (!res.ok || !json.success) {
            throw new Error(json.message || 'Failed to fetch pending payouts');
        }

        window.allPendingPayoutRequests = json.requests || [];
        if (window.selectedPayoutOrderIds && window.selectedPayoutOrderIds.size) {
            const validIds = new Set((window.allPendingPayoutRequests || []).map(r => String(r.orderId || r.id || '').trim()));
            Array.from(window.selectedPayoutOrderIds).forEach(id => {
                if (!validIds.has(id)) {
                    window.selectedPayoutOrderIds.delete(id);
                }
            });
        }
        filterPayoutsByDate();
    } catch (err) {
        console.error(err);
        listEl.innerHTML = `<div class="pending-payout-empty error">${escapePayoutHtml(err.message || 'Failed to load data')}</div>`;
        if (countEl) countEl.textContent = '0';
    }
}

function onPayoutDateRangeChange() {
    const range = document.getElementById('payout-date-range')?.value || 'all';
    const startEl = document.getElementById('payout-start-date');
    const endEl = document.getElementById('payout-end-date');

    const today = new Date().toISOString().split('T')[0];

    if (range === 'today') {
        if (startEl) { startEl.value = today; startEl.disabled = true; }
        if (endEl) { endEl.value = today; endEl.disabled = true; }
    } else if (range === 'yesterday') {
        const yDate = new Date();
        yDate.setDate(yDate.getDate() - 1);
        const yStr = yDate.toISOString().split('T')[0];
        if (startEl) { startEl.value = yStr; startEl.disabled = true; }
        if (endEl) { endEl.value = yStr; endEl.disabled = true; }
    } else if (range === 'custom') {
        if (startEl) startEl.disabled = false;
        if (endEl) endEl.disabled = false;
    } else {
        if (startEl) { startEl.value = ''; startEl.disabled = true; }
        if (endEl) { endEl.value = ''; endEl.disabled = true; }
    }

    filterPayoutsByDate();
}

function getPayoutTimestampMs(item) {
    if (!item) return 0;
    const raw = item.timestamp || item.createdAt || item.date || item.time;
    if (!raw) return 0;
    const t = new Date(raw).getTime();
    return Number.isNaN(t) ? 0 : t;
}

window.selectedPayoutMethodTab = 'all';

function renderMethodTabs(dateFilteredRequests) {
    const tabsContainer = document.getElementById('payout-method-tabs');
    if (!tabsContainer) return;

    const list = Array.isArray(dateFilteredRequests) ? dateFilteredRequests : [];
    const methodCounts = {};
    const totalCount = list.length;

    list.forEach(item => {
        const name = String(item.methodName || 'Unknown').trim();
        methodCounts[name] = (methodCounts[name] || 0) + 1;
    });

    const activeTab = window.selectedPayoutMethodTab || 'all';

    let html = `
        <button type="button" class="payout-tab-btn ${activeTab === 'all' ? 'active' : ''}" onclick="selectPayoutMethodTab('all')">
            <span>All Methods</span>
            <span class="payout-tab-count">${totalCount}</span>
        </button>
    `;

    Object.keys(methodCounts).sort().forEach(methodName => {
        const count = methodCounts[methodName];
        const isActive = activeTab.toLowerCase() === methodName.toLowerCase();
        const isUpiTab = methodName.toLowerCase().includes('upi');

        html += `
            <button type="button" class="payout-tab-btn ${isActive ? 'active' : ''}" onclick="selectPayoutMethodTab('${escapePayoutHtml(methodName)}')">
                <span>${escapePayoutHtml(methodName)}</span>
                <span class="payout-tab-count">${count}</span>
            </button>
        `;

        if (isUpiTab) {
            html += `
                <button type="button" onclick="startContinuousUpiPay()" style="background:#2563eb; color:#fff; border:none; padding:7px 14px; border-radius:30px; font-size:12.5px; font-weight:800; cursor:pointer; display:inline-flex; align-items:center; gap:6px; box-shadow:0 2px 8px rgba(37,99,235,0.25);">
                    <span>Quick Pay UPI</span>
                    <span style="background:rgba(255,255,255,0.25); padding:1px 6px; border-radius:10px; font-size:11px;">${count}</span>
                </button>
            `;
        }
    });

    tabsContainer.innerHTML = html;
}

function selectPayoutMethodTab(methodName) {
    window.selectedPayoutMethodTab = methodName || 'all';
    filterPayoutsByDate();
}

function filterPayoutsByDate() {
    const range = document.getElementById('payout-date-range')?.value || 'all';
    const startVal = document.getElementById('payout-start-date')?.value;
    const endVal = document.getElementById('payout-end-date')?.value;

    let dateFiltered = window.allPendingPayoutRequests || [];

    if (range !== 'all') {
        if (startVal) {
            const startTime = new Date(startVal + 'T00:00:00').getTime();
            dateFiltered = dateFiltered.filter(item => {
                const itemTime = getPayoutTimestampMs(item);
                return itemTime === 0 || itemTime >= startTime;
            });
        }
        if (endVal) {
            const endTime = new Date(endVal + 'T23:59:59').getTime();
            dateFiltered = dateFiltered.filter(item => {
                const itemTime = getPayoutTimestampMs(item);
                return itemTime === 0 || itemTime <= endTime;
            });
        }
    }

    renderCountryFilterOptions(dateFiltered);

    const selectedCountry = document.getElementById('payout-country-filter')?.value || 'all';
    let countryFiltered = dateFiltered;
    if (selectedCountry !== 'all') {
        countryFiltered = dateFiltered.filter(item => {
            const code = getPayoutCountryCode(item) || 'UNKNOWN';
            return code === selectedCountry;
        });
    }

    renderAmountFilterOptions(countryFiltered);

    const selectedAmount = document.getElementById('payout-amount-filter')?.value || 'all';
    let amountFiltered = countryFiltered;
    if (selectedAmount !== 'all') {
        const targetAmt = Number(selectedAmount);
        amountFiltered = countryFiltered.filter(item => {
            return Math.abs(Number(item.amount || 0) - targetAmt) < 0.001;
        });
    }

    renderMethodTabs(amountFiltered);

    let finalFiltered = amountFiltered;
    const activeTab = window.selectedPayoutMethodTab || 'all';
    if (activeTab !== 'all') {
        finalFiltered = amountFiltered.filter(item => {
            return String(item.methodName || '').trim().toLowerCase() === activeTab.trim().toLowerCase();
        });
    }

    const searchQuery = String(document.getElementById('payout-list-search')?.value || '').trim().toLowerCase();
    if (searchQuery) {
        finalFiltered = finalFiltered.filter(item => {
            const orderId = String(item.orderId || '').toLowerCase();
            const userId = String(item.userId || '').toLowerCase();
            const email = String(item.email || '').toLowerCase();
            return orderId.includes(searchQuery) || userId.includes(searchQuery) || email.includes(searchQuery);
        });
    }

    window.currentFilteredPayoutRequests = finalFiltered;
    renderPendingPayoutCards(finalFiltered);
    const countEl = document.getElementById('pending-count');
    if (countEl) countEl.textContent = String(finalFiltered.length);
}

function clearPayoutDateFilter() {
    const rangeEl = document.getElementById('payout-date-range');
    if (rangeEl) rangeEl.value = 'all';
    const countryEl = document.getElementById('payout-country-filter');
    if (countryEl) countryEl.value = 'all';
    const amountEl = document.getElementById('payout-amount-filter');
    if (amountEl) amountEl.value = 'all';
    const searchEl = document.getElementById('payout-list-search');
    if (searchEl) searchEl.value = '';
    window.selectedPayoutMethodTab = 'all';
    onPayoutDateRangeChange();
}

function renderPendingPayoutCards(requests) {
    const listEl = document.getElementById('pending-payout-list');
    const rows = Array.isArray(requests) ? requests : [];

    if (!rows.length) {
        listEl.innerHTML = '<div class="pending-payout-empty">No pending payout requests found.</div>';
        updatePayoutSelectionUI();
        return;
    }

    const cards = rows.map((item) => {
        const methodName = String(item.methodName || 'Unknown');
        const email = String(item.email || '');
        const userId = String(item.userId || '');
        const orderId = String(item.orderId || '');
        const symbol = String(item.symbol || '₹');
        const countryCode = getPayoutCountryCode(item);
        const countryLabel = countryCode ? getPayoutCountryLabel(countryCode) : 'N/A';
        const userCountryCode = String(item.userCountry || '').trim().toUpperCase();
        const countrySubNote = (countryCode && userCountryCode && userCountryCode !== countryCode && userCountryCode !== 'UNKNOWN')
            ? ` (Account: ${userCountryCode})`
            : '';
        const methodDataText = methodDataAsText(item.methodData || {});
        const isSelected = !!(window.selectedPayoutOrderIds && window.selectedPayoutOrderIds.has(orderId));

        return `
            <div class="pending-payout-card ${isSelected ? 'is-selected' : ''}"
                data-user-id="${escapePayoutHtml(userId)}"
                data-email="${escapePayoutHtml(email)}"
                data-order-id="${escapePayoutHtml(orderId)}"
                data-country="${escapePayoutHtml(countryCode)}"
                data-amount="${Number(item.amount) || 0}"
                data-coins="${Number(item.coins) || 0}"
                data-method-name="${escapePayoutHtml(methodName)}">

                <div class="pending-payout-head">
                    <div style="display:flex; align-items:center; gap:10px;">
                        <input type="checkbox" class="payout-card-select-cb" data-order-id="${escapePayoutHtml(orderId)}" onchange="togglePayoutOrderSelection('${escapePayoutHtml(orderId)}', this.checked)" ${isSelected ? 'checked' : ''} style="width:19px; height:19px; cursor:pointer; accent-color:#052e1f; flex-shrink:0;">
                        <div class="pending-payout-title">Order: ${escapePayoutHtml(orderId || 'N/A')}</div>
                    </div>
                    <div style="display:flex; align-items:center; gap:8px; flex-wrap:wrap;">
                        ${countryCode ? `<span style="border-radius:999px; border:1px solid #c7d2fe; background:#eef2ff; color:#3730a3; font-size:11.5px; font-weight:800; padding:3px 10px; display:inline-flex; align-items:center; gap:4px;" title="Redeem Request Country${escapePayoutHtml(countrySubNote)}">${escapePayoutHtml(countryLabel)}</span>` : ''}
                        <span class="pending-payout-status">PENDING</span>
                    </div>
                </div>

                <div class="pending-payout-grid">
                    <div class="pending-payout-item">
                        <span>Amount</span>
                        <strong>${escapePayoutHtml(symbol)}${formatPayoutNumber(item.amount, 2)}</strong>
                    </div>
                    <div class="pending-payout-item">
                        <span>Coins</span>
                        <strong>${formatPayoutNumber(item.coins, 0)}</strong>
                    </div>
                    <div class="pending-payout-item">
                        <span>Method</span>
                        <strong>${escapePayoutHtml(methodName)}</strong>
                    </div>
                    <div class="pending-payout-item">
                        <span>Country</span>
                        <strong>${escapePayoutHtml(countryLabel)}${countrySubNote ? `<small style="display:block; color:#64748b; font-weight:600; font-size:11px;">${escapePayoutHtml(countrySubNote.trim())}</small>` : ''}</strong>
                    </div>
                    <div class="pending-payout-item">
                        <span>User ID</span>
                        <strong>${escapePayoutHtml(userId || 'N/A')}</strong>
                    </div>
                    <div class="pending-payout-item">
                        <span>Email</span>
                        <strong>${escapePayoutHtml(email || 'N/A')}</strong>
                    </div>
                    <div class="pending-payout-item">
                        <span>Created</span>
                        <strong>${escapePayoutHtml(formatPayoutDate(item.timestamp))}</strong>
                    </div>
                </div>

                <div class="pending-method-block">
                    <div class="pending-method-label">${escapePayoutHtml(methodName)}: {}</div>
                    <pre>${escapePayoutHtml(methodDataText)}</pre>
                </div>

                <div class="pending-payout-actions">
                    <button class="pending-action-btn info" onclick="checkPayoutUserDetails(this)">Check User Details</button>
                    <button class="pending-action-btn success" onclick="proceedPendingPayout(this)">Proceed</button>
                    <button class="pending-action-btn danger" onclick="openRejectPayoutModal(this)">Reject</button>
                    <button class="pending-action-btn delete" onclick="deletePendingPayout(this)">Delete</button>
                </div>
            </div>
        `;
    }).join('');

    listEl.innerHTML = cards;
    updatePayoutSelectionUI();
}

function checkPayoutUserDetails(button) {
    const card = button.closest('.pending-payout-card');
    if (!card) return;

    const selectedApp = String(document.getElementById('appSelect')?.value || '').trim();
    const email = String(card.dataset.email || '').trim();
    const userId = String(card.dataset.userId || '').trim();
    const orderId = String(card.dataset.orderId || '').trim();

    if (!selectedApp) {
        showAlert('❌ Please select app first');
        return;
    }

    if (email) {
        openUserProfile(email, selectedApp, 'auto', orderId);
        return;
    }

    if (userId) {
        openUserProfile(userId, selectedApp, 'userId', orderId);
        return;
    }

    showAlert('❌ User email/userId not found for this request');
}

let currentUpiPayoutContext = null;

function isUpiPayoutMethod(item) {
    if (!item) return false;
    const name = String(item.methodName || '').trim().toLowerCase();
    return name === 'upi' || name.includes('upi');
}

function extractUpiVpa(item) {
    if (!item) return '';
    let mData = item.methodData || {};
    if (typeof mData === 'string') {
        try { mData = JSON.parse(mData); } catch (_) {}
    }
    const possible = [
        mData.upiId, mData.upi_id, mData.vpa, mData.upi, item.upiId, item.vpa
    ];
    for (const val of possible) {
        if (val && typeof val === 'string' && val.trim()) {
            return val.trim();
        }
    }
    return '';
}

function openUpiPayoutModal(item, upiVpa) {
    const modal = document.getElementById('upi-payout-modal');
    if (!modal) return;

    document.getElementById('upi-step-select').style.display = 'block';
    document.getElementById('upi-step-manual').style.display = 'none';
    const titleEl = document.getElementById('upi-modal-title');
    if (titleEl) titleEl.textContent = `${item.methodName || 'Payout'} Process (${item.orderId || 'Order'})`;

    modal.style.display = 'flex';
}

function closeUpiPayoutModal() {
    const modal = document.getElementById('upi-payout-modal');
    if (modal) modal.style.display = 'none';
    currentUpiPayoutContext = null;
}

function handleUpiSelectMode(mode) {
    if (!currentUpiPayoutContext) return;
    const { card, item, upiVpa } = currentUpiPayoutContext;

    if (mode === 'api') {
        closeUpiPayoutModal();
        showConfirm(`Process order ${item.orderId || ''} via API Gateway?`, async (ok) => {
            if (!ok) return;
            try {
                setPendingCardBusy(card, true);
                showLoading();
                const result = await callHandlePayoutAction(card, 'proceed');
                await loadPendingPayoutRequests();
                showAlert(result.message || 'API payout request processed.');
            } catch (err) {
                await loadPendingPayoutRequests();
                showAlert(`❌ ${escapePayoutHtml(err.message || 'API Process Failed')}`);
            } finally {
                hideLoading();
                setPendingCardBusy(card, false);
            }
        });
    } else if (mode === 'manual') {
        document.getElementById('upi-step-select').style.display = 'none';
        document.getElementById('upi-step-manual').style.display = 'block';

        const amount = Number(item.amount) || 0;
        const isUpi = isUpiPayoutMethod(item);

        const vpaEl = document.getElementById('upi-display-vpa');
        const amtEl = document.getElementById('upi-display-amount');
        const labelEl = document.getElementById('upi-recipient-label');

        if (amtEl) amtEl.textContent = `₹${formatPayoutNumber(amount, 2)}`;

        const qrContainer = document.getElementById('manual-qr-container');
        const voucherContainer = document.getElementById('manual-voucher-container');
        const voucherInput = document.getElementById('manual-voucher-input');
        const refIdInput = document.getElementById('manual-refid-input');
        if (voucherInput) voucherInput.value = '';
        if (refIdInput) refIdInput.value = '';

        if (isUpi) {
            if (labelEl) labelEl.textContent = 'Recipient UPI ID / VPA';
            if (vpaEl) vpaEl.textContent = upiVpa || 'N/A';
            if (qrContainer) qrContainer.style.display = 'flex';
            if (voucherContainer) voucherContainer.style.display = 'block';

            const payeeName = String(item.email || item.userId || 'User').split('@')[0];
            const upiNote = 'Game Dost Payout';
            const upiUrl = `upi://pay?pa=${encodeURIComponent(upiVpa)}&pn=${encodeURIComponent(payeeName)}&am=${amount}&tn=${encodeURIComponent(upiNote)}&cu=INR`;
            const qrImgUrl = `https://api.qrserver.com/v1/create-qr-code/?size=220x220&data=${encodeURIComponent(upiUrl)}`;

            const qrImg = document.getElementById('upi-qr-img');
            if (qrImg) qrImg.src = qrImgUrl;
        } else {
            if (labelEl) labelEl.textContent = `Recipient Details (${item.methodName || 'Payout'})`;
            if (vpaEl) vpaEl.textContent = `Email/User: ${item.email || item.userId || 'N/A'}`;
            if (qrContainer) qrContainer.style.display = 'none';
            if (voucherContainer) voucherContainer.style.display = 'block';
        }
    }
}

async function handleUpiManualAction(action) {
    if (!currentUpiPayoutContext) return;
    const { card, item } = currentUpiPayoutContext;

    if (action === 'reject') {
        closeUpiPayoutModal();
        openRejectPayoutModal(card || item);
        return;
    }

    const voucherInput = document.getElementById('manual-voucher-input');
    const refIdInput = document.getElementById('manual-refid-input');
    const redeemCode = voucherInput ? voucherInput.value.trim() : '';
    const refId = refIdInput ? refIdInput.value.trim() : '';

    closeUpiPayoutModal();

    showConfirm(`Mark Success for order ${item.orderId || ''}?`, async (ok) => {
        if (!ok) return;

        try {
            setPendingCardBusy(card, true);
            showLoading();

            const payload = {
                userId: item.userId || card.dataset.userId,
                orderId: item.orderId || card.dataset.orderId,
                action,
                app: String(document.getElementById('appSelect')?.value || '').trim(),
                redeemCode,
                refId
            };

            const res = await fetch('/handle-payout', {
                method: 'POST',
                headers: { 'Content-Type': 'application/json' },
                body: JSON.stringify(payload),
            });
            const json = await res.json();

            if (!res.ok || json.success === false) {
                throw new Error(json.message || 'Action failed');
            }

            await loadPendingPayoutRequests();
            showAlert(`✅ ${escapePayoutHtml(json.message || 'Action completed successfully')}`);
        } catch (err) {
            showAlert(`❌ ${escapePayoutHtml(err.message || 'Action failed')}`);
        } finally {
            hideLoading();
            setPendingCardBusy(card, false);
        }
    });
}

window.continuousUpiQueue = [];
window.continuousUpiIndex = 0;

function startContinuousUpiPay() {
    const list = window.allPendingPayoutRequests || [];
    const upiList = list.filter(item => {
        const methodName = String(item.methodName || '').toLowerCase();
        const vpa = extractUpiVpa(item);
        return methodName.includes('upi') || vpa.includes('@');
    });

    if (!upiList.length) {
        showAlert('ℹ️ No pending UPI payout requests found.');
        return;
    }

    window.continuousUpiQueue = upiList;
    window.continuousUpiIndex = 0;

    openContinuousUpiModal();
}

function openContinuousUpiModal() {
    const modal = document.getElementById('continuous-upi-modal');
    if (!modal) return;

    renderCurrentContinuousUpiItem();
    modal.style.display = 'flex';
}

function closeContinuousUpiModal() {
    const modal = document.getElementById('continuous-upi-modal');
    if (modal) modal.style.display = 'none';
    window.continuousUpiQueue = [];
    window.continuousUpiIndex = 0;
}

function renderCurrentContinuousUpiItem() {
    const queue = window.continuousUpiQueue || [];
    const idx = window.continuousUpiIndex || 0;

    if (idx >= queue.length) {
        closeContinuousUpiModal();
        showAlert('🎉 All pending UPI payouts in queue completed!', async () => {
            await loadPendingPayoutRequests();
        });
        return;
    }

    const item = queue[idx];
    const upiVpa = extractUpiVpa(item);
    const amount = Number(item.amount) || 0;

    const chipEl = document.getElementById('c-upi-progress-chip');
    const emailEl = document.getElementById('c-upi-email');
    const uidEl = document.getElementById('c-upi-uid');
    const vpaEl = document.getElementById('c-upi-vpa');
    const orderEl = document.getElementById('c-upi-order-id');
    const amtEl = document.getElementById('c-upi-amount');

    if (chipEl) chipEl.textContent = `${idx + 1} of ${queue.length} Pending`;
    if (emailEl) emailEl.textContent = item.email || 'N/A';
    if (uidEl) uidEl.textContent = item.userId || 'N/A';
    if (vpaEl) vpaEl.textContent = upiVpa || 'N/A';
    if (orderEl) orderEl.textContent = `Order: ${item.orderId || 'N/A'}`;
    if (amtEl) amtEl.textContent = `₹${formatPayoutNumber(amount, 2)}`;
}

function getUpiDeepLink(appType, vpa, payeeName, amount, note) {
    const params = `pa=${encodeURIComponent(vpa)}&pn=${encodeURIComponent(payeeName)}&am=${amount}&tn=${encodeURIComponent(note)}&cu=INR`;
    if (appType === 'gpay') return `tez://upi/pay?${params}`;
    if (appType === 'phonepe') return `phonepe://pay?${params}`;
    if (appType === 'paytm') return `paytmmp://pay?${params}`;
    return `upi://pay?${params}`;
}

function launchUpiAppForCurrentQueueItem(appType = 'generic') {
    const queue = window.continuousUpiQueue || [];
    const idx = window.continuousUpiIndex || 0;
    if (idx >= queue.length) return;

    const item = queue[idx];
    const upiVpa = extractUpiVpa(item);
    const amount = Number(item.amount) || 0;
    const payeeName = String(item.email || item.userId || 'User').split('@')[0];
    const upiNote = 'Game Dost Payout';

    const upiUrl = getUpiDeepLink(appType, upiVpa, payeeName, amount, upiNote);
    window.location.href = upiUrl;
}

async function processContinuousUpiAction(action) {
    const queue = window.continuousUpiQueue || [];
    const idx = window.continuousUpiIndex || 0;
    if (idx >= queue.length) return;

    const item = queue[idx];

    if (action === 'reject') {
        openRejectPayoutModal(item);
        return;
    }

    const selectedApp = String(document.getElementById('appSelect')?.value || '').trim();

    try {
        showLoading();
        const payload = {
            userId: item.userId,
            orderId: item.orderId,
            action,
            app: selectedApp
        };

        const res = await fetch('/handle-payout', {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify(payload),
        });
        const json = await res.json();

        if (!res.ok || json.success === false) {
            throw new Error(json.message || 'Action failed');
        }

        window.continuousUpiIndex = idx + 1;
        await loadPendingPayoutRequests();
        renderCurrentContinuousUpiItem();
    } catch (err) {
        showAlert(`❌ ${escapePayoutHtml(err.message || 'Action failed')}`);
    } finally {
        hideLoading();
    }
}

function proceedPendingPayout(button) {
    const card = button.closest('.pending-payout-card');
    if (!card) return;
    const orderId = String(card.dataset.orderId || '').trim() || 'N/A';

    const item = (window.allPendingPayoutRequests || []).find(r => String(r.orderId || r.id) === orderId) || {
        orderId,
        methodName: card.dataset.methodName,
        userId: card.dataset.userId,
        email: card.dataset.email,
        amount: card.dataset.amount,
    };

    const upiVpa = extractUpiVpa(item);

    currentUpiPayoutContext = { card, item, upiVpa };
    openUpiPayoutModal(item, upiVpa);
}

let currentRejectContext = null;

function openRejectPayoutModal(target) {
    let card = null;
    let item = null;

    if (target && target.nodeType) {
        card = target.closest('.pending-payout-card');
    }

    const orderId = card ? String(card.dataset.orderId || '').trim() : String(target?.orderId || target?.id || '').trim();
    const userId = card ? String(card.dataset.userId || '').trim() : String(target?.userId || '').trim();
    const email = card ? String(card.dataset.email || '').trim() : String(target?.email || '').trim();
    const amount = card ? Number(card.dataset.amount || 0) : Number(target?.amount || 0);

    item = (window.allPendingPayoutRequests || []).find(r => String(r.orderId || r.id) === orderId) || {
        orderId,
        userId,
        email,
        amount,
    };

    currentRejectContext = { card, item, orderId, userId };

    const modal = document.getElementById('reject-payout-modal');
    if (!modal) return;

    const subTitle = document.getElementById('reject-modal-subtitle');
    const userEl = document.getElementById('reject-modal-user');
    const amtEl = document.getElementById('reject-modal-amount');

    if (subTitle) subTitle.textContent = `Order: ${orderId || 'N/A'}`;
    if (userEl) userEl.textContent = email || userId || 'N/A';
    if (amtEl) amtEl.textContent = `₹${formatPayoutNumber(Number(item.amount) || amount || 0, 2)}`;

    const select = document.getElementById('reject-preset-select');
    if (select) select.value = '';
    const textarea = document.getElementById('reject-reason-textarea');
    if (textarea) textarea.value = '';

    modal.style.display = 'flex';
}

function closeRejectPayoutModal() {
    const modal = document.getElementById('reject-payout-modal');
    if (modal) modal.style.display = 'none';
    currentRejectContext = null;
}

function onRejectPresetChanged(val) {
    const textarea = document.getElementById('reject-reason-textarea');
    if (!textarea) return;
    if (val === '__custom__') {
        textarea.value = '';
        textarea.focus();
    } else if (val) {
        textarea.value = val;
    }
}

async function confirmRejectPayoutWithReason() {
    if (!currentRejectContext) return;
    const { card, item, orderId, userId } = currentRejectContext;

    const textarea = document.getElementById('reject-reason-textarea');
    const reason = textarea ? textarea.value.trim() : '';

    const confirmBtn = document.getElementById('reject-modal-confirm-btn');
    if (confirmBtn) confirmBtn.disabled = true;

    try {
        if (card) setPendingCardBusy(card, true);
        showLoading();

        const selectedApp = String(document.getElementById('appSelect')?.value || '').trim();
        const payload = {
            userId: userId || item?.userId || card?.dataset.userId,
            orderId: orderId || item?.orderId || card?.dataset.orderId,
            action: 'reject',
            app: selectedApp,
            reason: reason || 'Redeem Declined by Admin',
        };

        const res = await fetch('/handle-payout', {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify(payload),
        });

        const json = await res.json();
        if (!res.ok || json.success === false) {
            throw new Error(json.message || 'Reject failed');
        }

        closeRejectPayoutModal();
        const rejectedId = String(orderId || item?.orderId || card?.dataset?.orderId || '').trim();
        if (rejectedId) {
            window.allPendingPayoutRequests = (window.allPendingPayoutRequests || []).filter(item => String(item.orderId || item.id || '').trim() !== rejectedId);
            if (card) card.remove();
        }
        updatePayoutSelectionUI();
        filterPayoutsByDate();
        await loadPendingPayoutRequests();
        showAlert(`✅ ${escapePayoutHtml(json.message || 'Payout rejected and refunded successfully.')}`);
    } catch (err) {
        showAlert(`❌ ${escapePayoutHtml(err.message || 'Failed to reject payout')}`);
    } finally {
        hideLoading();
        if (confirmBtn) confirmBtn.disabled = false;
        if (card) setPendingCardBusy(card, false);
    }
}

function rejectPendingPayout(button) {
    openRejectPayoutModal(button);
}

// ----------------- REJECT ALL PENDING PAYOUTS -----------------
function openRejectAllPayoutsModal() {
    const list = window.currentFilteredPayoutRequests || window.allPendingPayoutRequests || [];
    const totalAll = (window.allPendingPayoutRequests || []).length;
    const modal = document.getElementById('reject-all-payouts-modal');
    if (!modal) return;

    if (totalAll === 0) {
        showAlert('ℹ️ No pending payout requests to reject.');
        return;
    }

    const countDisplay = document.getElementById('reject-all-count-display');
    if (countDisplay) {
        countDisplay.textContent = `${list.length} Filtered (${totalAll} Total Pending)`;
    }

    const filteredCountSpan = document.querySelector('.reject-all-filtered-count');
    if (filteredCountSpan) {
        filteredCountSpan.textContent = String(list.length);
    }

    modal.style.display = 'block';
}

function closeRejectAllPayoutsModal() {
    const modal = document.getElementById('reject-all-payouts-modal');
    if (modal) modal.style.display = 'none';
}

function onRejectAllPresetChanged(val) {
    const textarea = document.getElementById('reject-all-reason-textarea');
    if (!textarea) return;
    if (val === '__custom__') {
        textarea.value = '';
        textarea.focus();
    } else if (val) {
        textarea.value = val;
    }
}

async function confirmRejectAllPayouts() {
    const selectedApp = String(document.getElementById('appSelect')?.value || '').trim();
    if (!selectedApp) {
        showAlert('❌ Please select app first');
        return;
    }

    const scopeSelect = document.getElementById('reject-all-scope-select');
    const scope = scopeSelect ? scopeSelect.value : 'current';
    const textarea = document.getElementById('reject-all-reason-textarea');
    const reason = textarea ? textarea.value.trim() : 'Bulk Declined by Admin';

    let orderIds = [];
    let rejectAll = false;

    if (scope === 'all') {
        rejectAll = true;
    } else {
        const list = window.currentFilteredPayoutRequests || [];
        orderIds = list.map(item => item.orderId || item.id).filter(Boolean);
        if (orderIds.length === 0) {
            showAlert('❌ No records found in current filtered list to reject.');
            return;
        }
    }

    const countToReject = rejectAll ? (window.allPendingPayoutRequests || []).length : orderIds.length;
    const confirmed = confirm(`⚠️ Are you sure you want to REJECT and REFUND ${countToReject} pending payout request(s)?\nReason: "${reason}"\nThis action cannot be undone.`);
    if (!confirmed) return;

    const confirmBtn = document.getElementById('reject-all-confirm-btn');
    if (confirmBtn) confirmBtn.disabled = true;

    try {
        showLoading();
        const payload = {
            app: selectedApp,
            rejectAll,
            orderIds,
            reason: reason || 'Bulk Declined by Admin',
        };

        const res = await fetch('/handle-payout-bulk-reject', {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify(payload),
        });

        const json = await res.json();
        if (!res.ok || json.success === false) {
            throw new Error(json.message || 'Bulk rejection failed');
        }

        closeRejectAllPayoutsModal();
        if (rejectAll) {
            window.allPendingPayoutRequests = [];
            const listEl = document.getElementById('pending-payout-list');
            if (listEl) listEl.innerHTML = '<div class="pending-payout-empty">No pending payout requests found.</div>';
        } else {
            orderIds.forEach(id => {
                const cleanId = String(id).trim();
                window.allPendingPayoutRequests = (window.allPendingPayoutRequests || []).filter(item => String(item.orderId || item.id || '').trim() !== cleanId);
                const card = document.querySelector(`.pending-payout-card[data-order-id="${cleanId}"]`);
                if (card) card.remove();
            });
        }
        if (window.selectedPayoutOrderIds) window.selectedPayoutOrderIds.clear();
        updatePayoutSelectionUI();
        filterPayoutsByDate();
        await loadPendingPayoutRequests();
        showAlert(`✅ ${escapePayoutHtml(json.message || 'Payouts rejected and refunded successfully.')}`);
    } catch (err) {
        showAlert(`❌ ${escapePayoutHtml(err.message || 'Failed to bulk reject payouts')}`);
    } finally {
        hideLoading();
        if (confirmBtn) confirmBtn.disabled = false;
    }
}

// =========================================================================
// BATCH SELECTION & ACTIONS (PAY SELECTED / REJECT SELECTED)
// =========================================================================

window.selectedPayoutOrderIds = new Set();

function togglePayoutOrderSelection(orderId, isChecked) {
    if (!orderId) return;
    if (!window.selectedPayoutOrderIds) window.selectedPayoutOrderIds = new Set();

    if (isChecked) {
        window.selectedPayoutOrderIds.add(orderId);
    } else {
        window.selectedPayoutOrderIds.delete(orderId);
    }

    const card = document.querySelector(`.pending-payout-card[data-order-id="${orderId}"]`);
    if (card) {
        card.classList.toggle('is-selected', !!isChecked);
    }

    updatePayoutSelectionUI();
}

function toggleSelectAllPayouts(isChecked) {
    if (!window.selectedPayoutOrderIds) window.selectedPayoutOrderIds = new Set();
    const list = window.currentFilteredPayoutRequests || [];
    list.forEach(item => {
        const orderId = String(item.orderId || item.id || '').trim();
        if (orderId) {
            if (isChecked) {
                window.selectedPayoutOrderIds.add(orderId);
            } else {
                window.selectedPayoutOrderIds.delete(orderId);
            }
        }
    });

    document.querySelectorAll('.payout-card-select-cb').forEach(cb => {
        cb.checked = !!isChecked;
        const card = cb.closest('.pending-payout-card');
        if (card) card.classList.toggle('is-selected', !!isChecked);
    });

    updatePayoutSelectionUI();
}

function clearPayoutSelection() {
    if (window.selectedPayoutOrderIds) {
        window.selectedPayoutOrderIds.clear();
    }
    document.querySelectorAll('.payout-card-select-cb').forEach(cb => {
        cb.checked = false;
        const card = cb.closest('.pending-payout-card');
        if (card) card.classList.remove('is-selected');
    });
    updatePayoutSelectionUI();
}

function updatePayoutSelectionUI() {
    const selectedCount = window.selectedPayoutOrderIds ? window.selectedPayoutOrderIds.size : 0;
    const filteredList = window.currentFilteredPayoutRequests || [];
    const visibleCount = filteredList.length;

    const badge = document.getElementById('payout-selected-count-badge');
    if (badge) {
        badge.textContent = `${selectedCount} selected`;
        badge.style.background = selectedCount > 0 ? '#dcfce7' : '#e2e8f0';
        badge.style.color = selectedCount > 0 ? '#166534' : '#334155';
    }

    const clearBtn = document.getElementById('btn-clear-selection');
    if (clearBtn) {
        clearBtn.style.display = selectedCount > 0 ? 'inline-block' : 'none';
    }

    const payBtn = document.getElementById('btn-pay-selected');
    const payCountSpan = document.getElementById('btn-pay-selected-count');
    if (payBtn) {
        payBtn.disabled = selectedCount === 0;
        payBtn.style.opacity = selectedCount > 0 ? '1' : '0.5';
        payBtn.style.cursor = selectedCount > 0 ? 'pointer' : 'not-allowed';
    }
    if (payCountSpan) {
        payCountSpan.textContent = String(selectedCount);
    }

    const rejectBtn = document.getElementById('btn-reject-selected');
    const rejectCountSpan = document.getElementById('btn-reject-selected-count');
    if (rejectBtn) {
        rejectBtn.disabled = selectedCount === 0;
        rejectBtn.style.opacity = selectedCount > 0 ? '1' : '0.5';
        rejectBtn.style.cursor = selectedCount > 0 ? 'pointer' : 'not-allowed';
    }
    if (rejectCountSpan) {
        rejectCountSpan.textContent = String(selectedCount);
    }

    const selectAllCb = document.getElementById('payout-select-all');
    if (selectAllCb) {
        if (visibleCount === 0) {
            selectAllCb.checked = false;
            selectAllCb.indeterminate = false;
        } else {
            let visibleSelectedCount = 0;
            filteredList.forEach(item => {
                const oid = String(item.orderId || item.id || '').trim();
                if (window.selectedPayoutOrderIds && window.selectedPayoutOrderIds.has(oid)) visibleSelectedCount++;
            });

            if (visibleSelectedCount === visibleCount) {
                selectAllCb.checked = true;
                selectAllCb.indeterminate = false;
            } else if (visibleSelectedCount > 0) {
                selectAllCb.checked = false;
                selectAllCb.indeterminate = true;
            } else {
                selectAllCb.checked = false;
                selectAllCb.indeterminate = false;
            }
        }
    }
}

async function paySelectedPayouts() {
    const selectedApp = String(document.getElementById('appSelect')?.value || '').trim();
    if (!selectedApp) {
        showAlert('❌ Please select app first');
        return;
    }

    const orderIds = Array.from(window.selectedPayoutOrderIds || []);
    if (!orderIds.length) {
        showAlert('ℹ️ No payout requests selected.');
        return;
    }

    const confirmed = confirm(`Are you sure you want to process and pay ${orderIds.length} selected payout request(s) via API Gateway?`);
    if (!confirmed) return;

    const modal = document.getElementById('pay-selected-progress-modal');
    const titleEl = document.getElementById('pay-selected-modal-title');
    const progressFill = document.getElementById('pay-selected-progress-fill');
    const progressText = document.getElementById('pay-selected-progress-text');
    const resultEl = document.getElementById('pay-selected-modal-result');
    const closeBtn = document.getElementById('pay-selected-modal-close-btn');

    if (modal) modal.style.display = 'flex';
    if (closeBtn) closeBtn.style.display = 'none';
    if (resultEl) { resultEl.style.display = 'none'; resultEl.innerHTML = ''; }
    if (progressFill) progressFill.style.width = '0%';
    if (progressText) progressText.textContent = `Processing 0 / ${orderIds.length}...`;

    let successCount = 0;
    let failedCount = 0;
    const failedOrders = [];

    const requestMap = new Map();
    (window.allPendingPayoutRequests || []).forEach(r => {
        const oid = String(r.orderId || r.id || '').trim();
        if (oid) requestMap.set(oid, r);
    });

    for (let i = 0; i < orderIds.length; i++) {
        const orderId = orderIds[i];
        const item = requestMap.get(orderId) || {};
        const percent = Math.round(((i + 1) / orderIds.length) * 100);

        try {
            const res = await fetch('/handle-payout', {
                method: 'POST',
                headers: { 'Content-Type': 'application/json' },
                body: JSON.stringify({
                    userId: item.userId || '',
                    orderId: orderId,
                    action: 'proceed',
                    app: selectedApp,
                }),
            });

            let json = {};
            try { json = await res.json(); } catch (_) { json = {}; }

            if (res.ok && json.success !== false) {
                successCount++;
                window.selectedPayoutOrderIds.delete(orderId);
            } else {
                failedCount++;
                failedOrders.push({ orderId, reason: json.message || 'Failed' });
            }
        } catch (err) {
            failedCount++;
            failedOrders.push({ orderId, reason: err.message || 'Network error' });
        }

        if (progressFill) progressFill.style.width = `${percent}%`;
        if (progressText) progressText.textContent = `Processing ${i + 1} / ${orderIds.length}... (✅ ${successCount} | ❌ ${failedCount})`;
    }

    if (progressText) {
        progressText.textContent = `Completed! ✅ ${successCount} success | ❌ ${failedCount} failed out of ${orderIds.length}`;
    }

    if (resultEl) {
        let resultHtml = `<div style="display:flex; gap:10px; margin-bottom:8px;">`;
        resultHtml += `<div style="color:#16a34a; font-weight:700;">✅ ${successCount} Sent</div>`;
        resultHtml += `<div style="color:#dc2626; font-weight:700;">❌ ${failedCount} Failed</div>`;
        resultHtml += `</div>`;
        if (failedOrders.length) {
            resultHtml += `<strong>Failed Orders:</strong><ul style="margin:4px 0 0 16px; padding:0;">`;
            failedOrders.forEach(f => {
                resultHtml += `<li><strong>${escapePayoutHtml(f.orderId)}</strong>: ${escapePayoutHtml(f.reason)}</li>`;
            });
            resultHtml += `</ul>`;
        }
        resultEl.innerHTML = resultHtml;
        resultEl.style.display = 'block';
    }

    if (closeBtn) closeBtn.style.display = 'block';

    updatePayoutSelectionUI();
    await loadPendingPayoutRequests();
}

function closePaySelectedProgressModal() {
    const modal = document.getElementById('pay-selected-progress-modal');
    if (modal) modal.style.display = 'none';
}

function openRejectSelectedPayoutsModal() {
    const orderIds = Array.from(window.selectedPayoutOrderIds || []);
    if (!orderIds.length) {
        showAlert('ℹ️ No payout requests selected.');
        return;
    }

    const modal = document.getElementById('reject-selected-payouts-modal');
    if (!modal) return;

    const countDisplay = document.getElementById('reject-selected-count-display');
    if (countDisplay) {
        countDisplay.textContent = `${orderIds.length} Payout Request(s) Selected`;
    }

    modal.style.display = 'flex';
}

function closeRejectSelectedPayoutsModal() {
    const modal = document.getElementById('reject-selected-payouts-modal');
    if (modal) modal.style.display = 'none';
}

function onRejectSelectedPresetChanged(val) {
    const textarea = document.getElementById('reject-selected-reason-textarea');
    if (!textarea) return;
    if (val === '__custom__') {
        textarea.value = '';
        textarea.focus();
    } else if (val) {
        textarea.value = val;
    }
}

async function confirmRejectSelectedPayouts() {
    const selectedApp = String(document.getElementById('appSelect')?.value || '').trim();
    if (!selectedApp) {
        showAlert('❌ Please select app first');
        return;
    }

    const orderIds = Array.from(window.selectedPayoutOrderIds || []);
    if (!orderIds.length) {
        showAlert('❌ No requests selected to reject.');
        return;
    }

    const textarea = document.getElementById('reject-selected-reason-textarea');
    const reason = textarea ? textarea.value.trim() : 'Bulk Declined by Admin';

    const confirmed = confirm(`⚠️ Are you sure you want to REJECT and REFUND ${orderIds.length} selected payout request(s)?\nReason: "${reason}"\nThis action cannot be undone.`);
    if (!confirmed) return;

    const confirmBtn = document.getElementById('reject-selected-confirm-btn');
    if (confirmBtn) confirmBtn.disabled = true;

    try {
        showLoading();
        const payload = {
            app: selectedApp,
            rejectAll: false,
            orderIds,
            reason: reason || 'Bulk Declined by Admin',
        };

        const res = await fetch('/handle-payout-bulk-reject', {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify(payload),
        });

        const json = await res.json();
        if (!res.ok || json.success === false) {
            throw new Error(json.message || 'Selected rejection failed');
        }

        orderIds.forEach(id => {
            const cleanId = String(id).trim();
            window.allPendingPayoutRequests = (window.allPendingPayoutRequests || []).filter(item => String(item.orderId || item.id || '').trim() !== cleanId);
            const card = document.querySelector(`.pending-payout-card[data-order-id="${cleanId}"]`);
            if (card) card.remove();
        });

        window.selectedPayoutOrderIds.clear();
        updatePayoutSelectionUI();
        filterPayoutsByDate();
        closeRejectSelectedPayoutsModal();
        await loadPendingPayoutRequests();
        showAlert(`✅ ${escapePayoutHtml(json.message || 'Selected payouts rejected and refunded successfully.')}`);
    } catch (err) {
        showAlert(`❌ ${escapePayoutHtml(err.message || 'Failed to reject selected payouts')}`);
    } finally {
        hideLoading();
        if (confirmBtn) confirmBtn.disabled = false;
    }
}

function deletePendingPayout(button) {
    const card = button.closest('.pending-payout-card');
    if (!card) return;
    const orderId = String(card.dataset.orderId || '').trim() || 'N/A';
    const userId = String(card.dataset.userId || '').trim();
    const selectedApp = String(document.getElementById('appSelect')?.value || '').trim();

    if (!selectedApp) {
        showAlert('❌ Please select app first');
        return;
    }

    showConfirm(`⚠️ Are you sure you want to permanently DELETE payout request ${orderId}?\nThis will remove the request from the list and database.`, async (ok) => {
        if (!ok) return;

        try {
            setPendingCardBusy(card, true);
            showLoading();

            const payload = {
                userId,
                orderId,
                action: 'delete',
                app: selectedApp,
            };

            const res = await fetch('/handle-payout', {
                method: 'POST',
                headers: { 'Content-Type': 'application/json' },
                body: JSON.stringify(payload),
            });

            const json = await res.json();
            if (!res.ok || json.success === false) {
                throw new Error(json.message || 'Failed to delete payout request');
            }

            await loadPendingPayoutRequests();
            showAlert(`🗑️ ${escapePayoutHtml(json.message || 'Payout request deleted successfully.')}`);
        } catch (err) {
            showAlert(`❌ ${escapePayoutHtml(err.message || 'Failed to delete payout')}`);
        } finally {
            hideLoading();
            setPendingCardBusy(card, false);
        }
    });
}

async function bulkSendPayoutRequests() {
    const selectedApp = String(document.getElementById('appSelect')?.value || '').trim();
    const countInput = document.getElementById('bulk-count');
    const sendBtn = document.getElementById('bulk-send-btn');
    const progressEl = document.getElementById('bulk-progress');
    const progressFill = document.getElementById('bulk-progress-fill');
    const progressText = document.getElementById('bulk-progress-text');
    const resultEl = document.getElementById('bulk-result');

    if (!selectedApp) {
        showAlert('❌ Please select app first');
        return;
    }

    const count = Math.max(1, Math.min(500, parseInt(countInput?.value || '5', 10) || 5));

    // Fetch current pending list
    let pendingRequests = [];
    try {
        const res = await fetch('/pending-payout-requests', {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({ selectedApp }),
        });
        const json = await res.json();

        if (!res.ok || !json.success) {
            throw new Error(json.message || 'Failed to fetch pending payouts');
        }

        pendingRequests = (json.requests || []).filter(r => r.status === 'pending');
    } catch (err) {
        showAlert(`❌ ${err.message || 'Failed to load pending requests'}`);
        return;
    }

    if (!pendingRequests.length) {
        showAlert('ℹ️ No pending payout requests found.');
        return;
    }

    const toProcess = pendingRequests.slice(0, count);
    const totalCount = toProcess.length;

    showConfirm(`Send ${totalCount} payout request${totalCount > 1 ? 's' : ''} for processing?`, async (ok) => {
        if (!ok) return;

        // Disable UI
        sendBtn.disabled = true;
        sendBtn.classList.add('is-busy');
        countInput.disabled = true;
        progressEl.style.display = 'block';
        resultEl.style.display = 'none';
        progressFill.style.width = '0%';
        progressText.textContent = `Processing 0 / ${totalCount}...`;

        let successCount = 0;
        let failedCount = 0;
        const failedOrders = [];

        for (let i = 0; i < toProcess.length; i++) {
            const item = toProcess[i];
            const percent = Math.round(((i + 1) / totalCount) * 100);

            try {
                const res = await fetch('/handle-payout', {
                    method: 'POST',
                    headers: { 'Content-Type': 'application/json' },
                    body: JSON.stringify({
                        userId: item.userId || '',
                        orderId: item.orderId || item.id || '',
                        action: 'proceed',
                        app: selectedApp,
                    }),
                });

                let json = {};
                try { json = await res.json(); } catch (_) { json = {}; }

                if (res.ok && json.success !== false) {
                    successCount++;
                } else {
                    failedCount++;
                    failedOrders.push({ orderId: item.orderId, reason: json.message || 'Failed' });
                }
            } catch (err) {
                failedCount++;
                failedOrders.push({ orderId: item.orderId, reason: err.message || 'Network error' });
            }

            // Update progress
            progressFill.style.width = `${percent}%`;
            progressText.textContent = `Processing ${i + 1} / ${totalCount}... (✅ ${successCount} | ❌ ${failedCount})`;
        }

        // Show result
        progressText.textContent = `Done! ✅ ${successCount} success | ❌ ${failedCount} failed out of ${totalCount}`;

        let resultHtml = `<div class="bulk-result-summary">`;
        resultHtml += `<div class="bulk-result-stat success"><span>✅</span> ${successCount} Sent</div>`;
        resultHtml += `<div class="bulk-result-stat failed"><span>❌</span> ${failedCount} Failed</div>`;
        resultHtml += `</div>`;

        if (failedOrders.length) {
            resultHtml += `<div class="bulk-result-failures"><strong>Failed Orders:</strong><ul>`;
            failedOrders.forEach(f => {
                resultHtml += `<li><strong>${escapePayoutHtml(f.orderId)}</strong>: ${escapePayoutHtml(f.reason)}</li>`;
            });
            resultHtml += `</ul></div>`;
        }

        resultEl.innerHTML = resultHtml;
        resultEl.style.display = 'block';

        // Re-enable UI
        sendBtn.disabled = false;
        sendBtn.classList.remove('is-busy');
        countInput.disabled = false;

        // Refresh list
        await loadPendingPayoutRequests();
    });
}

document.getElementById('appSelect')?.addEventListener('change', () => {
    loadPendingPayoutRequests();
});

document.addEventListener('DOMContentLoaded', () => {
    loadPendingPayoutRequests();
});

// =========================================================================
// CORPORATE BANK BULK PAYOUT EXPORT (NEFT / IMPS) ENGINE
// =========================================================================

function isBankOrImpsPayout(item) {
    if (!item) return false;
    const m = String(item.methodName || '').toLowerCase().trim();
    if (m.includes('bank') || m.includes('imps') || m.includes('neft') || m.includes('transfer')) return true;
    const d = item.methodData || item.methodDetails || {};
    if (d.accountnumbe_r || d.accountNumber || d.account_number || d.accountNo || d.ifsc_code || d.ifscCode) return true;
    return false;
}

function openBankExportModal() {
    const modal = document.getElementById('bank-export-modal');
    if (!modal) return;

    // Load saved settings from localStorage
    const savedSerial = localStorage.getItem('corp_bank_export_serial') || '000001';
    const savedSourceAc = localStorage.getItem('corp_bank_source_ac') || '4530020001274570';
    const savedSourceNarr = localStorage.getItem('corp_bank_source_narr') || 'Salary Oct 2026';
    const savedDestNarr = localStorage.getItem('corp_bank_dest_narr') || 'Reward';
    const savedType = localStorage.getItem('corp_bank_payment_type') || 'NEFT';

    const serialEl = document.getElementById('bank-export-serial');
    if (serialEl) serialEl.value = savedSerial;

    const sourceAcEl = document.getElementById('bank-export-source-ac');
    if (sourceAcEl) sourceAcEl.value = savedSourceAc;

    const sourceNarrEl = document.getElementById('bank-export-source-narr');
    if (sourceNarrEl) sourceNarrEl.value = savedSourceNarr;

    const destNarrEl = document.getElementById('bank-export-dest-narr');
    if (destNarrEl) destNarrEl.value = savedDestNarr;

    const paymentTypeEl = document.getElementById('bank-export-payment-type');
    if (paymentTypeEl) paymentTypeEl.value = savedType;

    updateBankExportPreview();
    modal.style.display = 'flex';
}

function closeBankExportModal() {
    const modal = document.getElementById('bank-export-modal');
    if (modal) modal.style.display = 'none';
}

function getBankExportEligibleRecords() {
    const scope = document.getElementById('bank-export-records-scope')?.value || 'all_bank_pending';
    const allPending = Array.isArray(window.allPendingPayoutRequests) ? window.allPendingPayoutRequests : [];
    const currentFiltered = Array.isArray(window.currentFilteredPayoutRequests) ? window.currentFilteredPayoutRequests : allPending;

    if (scope === 'all_bank_pending') {
        return allPending.filter(isBankOrImpsPayout);
    } else if (scope === 'filtered_bank_only') {
        return currentFiltered.filter(isBankOrImpsPayout);
    } else if (scope === 'all_filtered') {
        return currentFiltered;
    }
    return allPending.filter(isBankOrImpsPayout);
}

function getBankFormattedDateStr() {
    const now = new Date();
    const dd = String(now.getDate()).padStart(2, '0');
    const mm = String(now.getMonth() + 1).padStart(2, '0');
    const yy = String(now.getFullYear()).slice(-2);
    return `${dd}${mm}${yy}`;
}

function updateBankExportPreview() {
    const serialInput = document.getElementById('bank-export-serial');
    let serialVal = String(serialInput?.value || '1').trim();
    if (serialVal.length > 0 && serialVal.length < 6) {
        serialVal = String(parseInt(serialVal, 10) || 1).padStart(6, '0');
    } else if (!serialVal) {
        serialVal = '000001';
    }

    const fmt = document.getElementById('bank-export-format')?.value || 'xlsx';
    const ext = fmt === 'csv' ? '.csv' : (fmt === 'tsv' ? '.tsv' : '.xlsx');
    const dateStr = getBankFormattedDateStr();
    const filename = `External_TransferFile_${dateStr}_${serialVal}${ext}`;

    const previewEl = document.getElementById('bank-export-filename-preview');
    if (previewEl) previewEl.textContent = filename;

    const records = getBankExportEligibleRecords();
    const countBadge = document.getElementById('bank-export-count-badge');
    const alertBox = document.getElementById('bank-export-alert-box');
    const btnExport = document.getElementById('btn-do-bank-export');

    if (countBadge) {
        countBadge.textContent = `${records.length} Records Ready`;
        countBadge.style.background = records.length > 0 ? '#0284c7' : '#94a3b8';
    }

    if (alertBox) {
        if (records.length === 0) {
            alertBox.style.background = '#fef2f2';
            alertBox.style.borderColor = '#fecaca';
            alertBox.style.color = '#991b1b';
            alertBox.innerHTML = `⚠️ No eligible records found under selected scope. Ensure there are pending Bank/IMPS requests.`;
            if (btnExport) btnExport.disabled = true;
        } else {
            alertBox.style.background = '#eff6ff';
            alertBox.style.borderColor = '#bfdbfe';
            alertBox.style.color = '#1e40af';
            alertBox.innerHTML = `ℹ️ <b>${records.length} records</b> ready. File strictly adheres to 12-column Corporate Portal NEFT/IMPS format.`;
            if (btnExport) btnExport.disabled = false;
        }
    }
}

function executeBankBulkExport() {
    const records = getBankExportEligibleRecords();
    if (!records || records.length === 0) {
        alert('No eligible records available to export.');
        return;
    }

    const sourceAc = String(document.getElementById('bank-export-source-ac')?.value || '4530020001274570').trim();
    const paymentType = String(document.getElementById('bank-export-payment-type')?.value || 'NEFT').trim().toUpperCase();
    const sourceNarr = String(document.getElementById('bank-export-source-narr')?.value || 'Salary Oct 2026').trim();
    const destNarr = String(document.getElementById('bank-export-dest-narr')?.value || 'Reward').trim();
    const fmt = document.getElementById('bank-export-format')?.value || 'xlsx';

    let serialVal = String(document.getElementById('bank-export-serial')?.value || '1').trim();
    serialVal = String(parseInt(serialVal, 10) || 1).padStart(6, '0');

    // Save user preferences
    localStorage.setItem('corp_bank_source_ac', sourceAc);
    localStorage.setItem('corp_bank_source_narr', sourceNarr);
    localStorage.setItem('corp_bank_dest_narr', destNarr);
    localStorage.setItem('corp_bank_payment_type', paymentType);

    const dateStr = getBankFormattedDateStr();
    const ext = fmt === 'csv' ? '.csv' : (fmt === 'tsv' ? '.tsv' : '.xlsx');
    const filename = `External_TransferFile_${dateStr}_${serialVal}${ext}`;

    const HEADERS_12 = [
        'Sr No',
        'Payment Type',
        'Source Account Number',
        'Beneficiary Account Number',
        'Beneficiary Name',
        'Amount',
        'IFSC Code',
        'Beneficiary Bank Name',
        'Source Narration',
        'Destination Narration',
        'Beneficiary Email',
        'Order ID'
    ];

    const dataRows = records.map((item, idx) => {
        const d = item.methodData || item.methodDetails || {};
        const accountNo = String(d.accountnumbe_r || d.accountNumber || d.account_number || d.accountNo || d.accNo || d.account || '').trim();
        const beneficiaryName = String(d.name || d.accountHolderName || d.holderName || d.beneficiaryName || item.displayName || item.email || '').trim();
        const ifscCode = String(d.ifsc_code || d.ifscCode || d.ifsc || '').trim().toUpperCase();
        const bankName = String(d.bank_nam_e || d.bankName || d.bank || '').trim();
        const amount = Number(item.amount || 0).toFixed(2);
        const email = String(item.email || d.email || '').trim();
        const orderId = String(item.orderId || '').trim();

        return [
            idx + 1,
            paymentType,
            sourceAc,
            accountNo,
            beneficiaryName,
            amount,
            ifscCode,
            bankName,
            sourceNarr,
            destNarr,
            email,
            orderId
        ];
    });

    if (fmt === 'xlsx' && typeof XLSX !== 'undefined') {
        const sheetData = [HEADERS_12, ...dataRows];
        const ws = XLSX.utils.aoa_to_sheet(sheetData);

        // Explicitly set cell types to text for Account Numbers & IFSC to prevent leading zeroes loss or scientific notation
        const range = XLSX.utils.decode_range(ws['!ref']);
        for (let R = 1; R <= range.e.r; ++R) {
            // Col 2: Source Account
            const c2 = XLSX.utils.encode_cell({ r: R, c: 2 });
            if (ws[c2]) { ws[c2].t = 's'; ws[c2].z = '@'; }
            // Col 3: Beneficiary Account
            const c3 = XLSX.utils.encode_cell({ r: R, c: 3 });
            if (ws[c3]) { ws[c3].t = 's'; ws[c3].z = '@'; }
            // Col 6: IFSC
            const c6 = XLSX.utils.encode_cell({ r: R, c: 6 });
            if (ws[c6]) { ws[c6].t = 's'; ws[c6].z = '@'; }
        }

        ws['!cols'] = [
            { wch: 8 },  // Sr No
            { wch: 14 }, // Payment Type
            { wch: 24 }, // Source Account Number
            { wch: 24 }, // Beneficiary Account Number
            { wch: 28 }, // Beneficiary Name
            { wch: 14 }, // Amount
            { wch: 16 }, // IFSC Code
            { wch: 24 }, // Beneficiary Bank Name
            { wch: 20 }, // Source Narration
            { wch: 20 }, // Destination Narration
            { wch: 28 }, // Beneficiary Email
            { wch: 26 }, // Order ID
        ];

        const wb = XLSX.utils.book_new();
        XLSX.utils.book_append_sheet(wb, ws, "TransferFile");
        XLSX.writeFile(wb, filename);
    } else {
        // CSV or TSV fallback
        const delimiter = fmt === 'tsv' ? '\t' : ',';
        const fileContent = '\uFEFF' + [HEADERS_12, ...dataRows].map(row => {
            return row.map(cell => {
                const str = String(cell !== undefined && cell !== null ? cell : '');
                if (fmt === 'tsv') {
                    return str.replace(/[\t\n\r]/g, ' ');
                }
                if (str.includes(',') || str.includes('"') || str.includes('\n')) {
                    return '"' + str.replace(/"/g, '""') + '"';
                }
                return str;
            }).join(delimiter);
        }).join('\r\n');

        const mimeType = fmt === 'tsv' ? 'text/tab-separated-values;charset=utf-8' : 'text/csv;charset=utf-8';
        const blob = new Blob([fileContent], { type: mimeType });
        const url = URL.createObjectURL(blob);
        const a = document.createElement('a');
        a.href = url;
        a.download = filename;
        document.body.appendChild(a);
        a.click();
        setTimeout(() => {
            document.body.removeChild(a);
            URL.revokeObjectURL(url);
        }, 500);
    }

    // Auto-increment 6-digit serial for next export
    const nextSerialNum = (parseInt(serialVal, 10) || 1) + 1;
    const nextSerialStr = String(nextSerialNum).padStart(6, '0');
    localStorage.setItem('corp_bank_export_serial', nextSerialStr);

    const serialInputEl = document.getElementById('bank-export-serial');
    if (serialInputEl) serialInputEl.value = nextSerialStr;
    updateBankExportPreview();

    closeBankExportModal();

    if (typeof showAlert === 'function') {
        showAlert(`✅ Exported ${dataRows.length} records to ${filename}`);
    } else {
        alert(`✅ Exported ${dataRows.length} records to ${filename}`);
    }
}
