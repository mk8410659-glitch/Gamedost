const axios = require('axios');
const crypto = require('crypto');

/**
 * Extracts a numeric target level from an event object or falls back to 1-based index.
 */
function resolveTargetLevel(event, index) {
    if (event && event.targetLevel !== undefined && event.targetLevel !== null && String(event.targetLevel).trim() !== '') {
        const parsed = parseInt(event.targetLevel, 10);
        if (!Number.isNaN(parsed) && parsed > 0) return parsed;
    }
    const candidates = [event?.label, event?.name, event?.eventId];
    for (const raw of candidates) {
        const str = String(raw || '');
        const match = str.match(/(?:level|lvl|lv|stage|step)[\s_-]*(\d+)/i) || str.match(/\b(\d+)\b/);
        if (match && match[1]) {
            const num = parseInt(match[1], 10);
            if (!Number.isNaN(num) && num > 0) return num;
        }
    }
    return index + 1;
}

/**
 * Pushes Multi-Event / Multi-Event with Package config to a remote PHP game's auto_config.php endpoint
 * using HMAC-SHA256 + timestamp + nonce anti-replay headers.
 */
async function pushAutoConfig({ endpointUrl, apiSecret, appName = 'gamedost', offer = {}, events = [] }) {
    const cleanUrl = String(endpointUrl || '').trim();
    const cleanSecret = String(apiSecret || '').trim();
    const cleanAppName = String(appName || 'gamedost').trim() || 'gamedost';

    if (!cleanUrl || !/^https?:\/\//i.test(cleanUrl)) {
        return { success: false, message: 'Invalid remote PHP endpoint URL' };
    }
    if (!cleanSecret) {
        return { success: false, message: 'Auto-Config Secret Key is required' };
    }
    if (!Array.isArray(events) || events.length === 0) {
        return { success: false, message: 'At least one event is required for Auto-Config sync' };
    }

    const baseDomain = 'https://gamedost.zodplaygames.com';
    const postbackUrlTemplate = `${baseDomain}/cpa-postback?userId={userId}&appName={appName}&offerId={offerId}&secret={secret}&eventId={eventId}`;

    const mappedEvents = events.map((ev, idx) => ({
        eventId: String(ev.eventId || `event_${idx + 1}`).trim(),
        name: String(ev.name || ev.label || `Event ${idx + 1}`).trim(),
        targetLevel: resolveTargetLevel(ev, idx),
        coins: Number(ev.coins || ev.payout || 0),
    }));

    const payload = {
        appName: cleanAppName,
        offerId: String(offer.offerId || '').trim(),
        offerName: String(offer.offerName || '').trim(),
        packageName: String(offer.packageName || '').trim(),
        secretKey: String(offer.secretKey || '').trim(),
        postbackUrlTemplate,
        events: mappedEvents,
    };

    const rawBody = JSON.stringify(payload);
    const timestamp = String(Math.floor(Date.now() / 1000));
    const nonce = crypto.randomBytes(16).toString('hex');
    const signature = crypto
        .createHmac('sha256', cleanSecret)
        .update(`${timestamp}.${rawBody}`)
        .digest('hex');

    try {
        const response = await axios.post(cleanUrl, rawBody, {
            headers: {
                'Content-Type': 'application/json',
                'X-Auto-Config-Key': cleanSecret,
                'X-Timestamp': timestamp,
                'X-Nonce': nonce,
                'X-Signature': signature,
            },
            timeout: 15000,
        });

        const data = response.data || {};
        return {
            success: Boolean(data.success),
            message: data.message || 'Auto-Config synced successfully',
            data,
        };
    } catch (err) {
        const remoteMsg = err?.response?.data?.message || err?.message || 'Unknown sync error';
        return {
            success: false,
            message: `Auto-Config sync failed: ${remoteMsg}`,
        };
    }
}

module.exports = {
    pushAutoConfig,
    resolveTargetLevel,
};
