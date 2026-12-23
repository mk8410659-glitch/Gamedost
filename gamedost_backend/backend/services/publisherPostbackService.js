const axios = require('axios');
const crypto = require('crypto');
const PublisherPostback = require('../admin/models/publisherPostback');
const TrackerClick = require('../admin/models/trackerClick');
const PostbackLog = require('../admin/models/postbackLogs');

/**
 * Publisher Postback Dispatcher
 * Dispatches S2S callbacks to partner/clone apps when an attributed user completes an event.
 */
async function triggerOutgoingPostback({ user, offerId, coins, eventId }) {
    try {
        if (!user || !user.publisherRef || !user.publisherUid) {
            return;
        }

        const publisher = await PublisherPostback.findOne({ referCode: user.publisherRef, isActive: true });
        if (!publisher) {
            console.log(`ℹ️ Outgoing Postback: No active publisher found for referCode "${user.publisherRef}"`);
            return;
        }

        // Check if this offerId is assigned to the publisher
        const isAssigned = Array.isArray(publisher.assignedTasks) && (
            publisher.assignedTasks.includes(offerId) ||
            publisher.assignedTasks.includes('all') ||
            publisher.assignedTasks.includes(eventId)
        );

        if (!isAssigned) {
            console.log(`ℹ️ Outgoing Postback: Offer "${offerId}" is not assigned to publisher "${user.publisherRef}"`);
            return;
        }

        const subEventId = eventId || '';
        const payoutCoins = Number(coins || 0);
        const userGaid = user.gaid || '';
        const userPubUid = user.publisherUid || '';

        let targetUrl = publisher.postbackUrl.trim();

        // 1. Replace non-sig dynamic macros
        let resolvedUrl = targetUrl
            .replace(/\{USER_ID\}/gi, encodeURIComponent(userPubUid))
            .replace(/\{user_id\}/gi, encodeURIComponent(userPubUid))
            .replace(/\{offer_id\}/gi, encodeURIComponent(offerId))
            .replace(/\{coins\}/gi, encodeURIComponent(payoutCoins))
            .replace(/\{payout\}/gi, encodeURIComponent(payoutCoins))
            .replace(/\{eventId\}/gi, encodeURIComponent(subEventId))
            .replace(/\{event_id\}/gi, encodeURIComponent(subEventId))
            .replace(/\{gaid\}/gi, encodeURIComponent(userGaid))
            .replace(/\{refer_code\}/gi, encodeURIComponent(user.publisherRef))
            .replace(/\{tracker_code\}/gi, encodeURIComponent(user.publisherRef));

        // 2. Determine if destination is incoming-promo or incoming-task
        const isIncomingPromo = resolvedUrl.includes('/incoming-promo') || resolvedUrl.includes('tracker_code=');

        let signature = '';
        if (isIncomingPromo) {
            // Extract the event param from the resolved URL if present (e.g. event=panda)
            let extractedEvent = '';
            const match = resolvedUrl.match(/[?&]event=([^&#]+)/i);
            if (match && match[1]) {
                extractedEvent = decodeURIComponent(match[1]);
            } else {
                extractedEvent = subEventId || offerId || '';
            }
            // sha256(secretKey:user_id:event)
            const rawString = `${publisher.secretKey}:${userPubUid}:${extractedEvent}`;
            signature = crypto.createHash('sha256').update(rawString).digest('hex');
        } else {
            // Standard incoming-task: sha256(secretKey:user_id:offer_id:coins:eventId)
            const rawString = `${publisher.secretKey}:${userPubUid}:${offerId}:${payoutCoins}:${subEventId}`;
            signature = crypto.createHash('sha256').update(rawString).digest('hex');
        }

        // 3. Inject signature
        if (/\{sig\}|\{SHA256_SIG\}/i.test(resolvedUrl)) {
            resolvedUrl = resolvedUrl
                .replace(/\{sig\}/gi, signature)
                .replace(/\{SHA256_SIG\}/gi, signature);
        } else if (!resolvedUrl.includes('sig=')) {
            const connector = resolvedUrl.includes('?') ? '&' : '?';
            if (isIncomingPromo) {
                resolvedUrl = `${resolvedUrl}${connector}sig=${signature}`;
            } else {
                resolvedUrl = `${resolvedUrl}${connector}user_id=${encodeURIComponent(userPubUid)}&offer_id=${encodeURIComponent(offerId)}&coins=${encodeURIComponent(payoutCoins)}&eventId=${encodeURIComponent(subEventId)}&sig=${signature}&refer_code=${encodeURIComponent(user.publisherRef)}&gaid=${encodeURIComponent(userGaid)}`;
            }
        }

        targetUrl = resolvedUrl;

        console.log(`📡 Triggering publisher postback request: ${targetUrl}`);

        let responseStatus = 0;
        let responseBody = '';
        const sentAt = new Date();

        try {
            const res = await axios.get(targetUrl, {
                timeout: 10000,
                headers: { 'User-Agent': 'GameDost-S2S/2.0' }
            });
            responseStatus = res.status;
            responseBody = typeof res.data === 'object' ? JSON.stringify(res.data) : String(res.data);
            console.log(`✅ Publisher postback success [${responseStatus}]:`, responseBody);
        } catch (httpErr) {
            responseStatus = httpErr.response ? httpErr.response.status : 500;
            responseBody = httpErr.response && httpErr.response.data
                ? (typeof httpErr.response.data === 'object' ? JSON.stringify(httpErr.response.data) : String(httpErr.response.data))
                : httpErr.message;
            console.error(`⚠️ Publisher postback failed [${responseStatus}]:`, responseBody);
        }

        const isSuccess = responseStatus >= 200 && responseStatus < 300;

        // 1. Update TrackerClick with postback results
        try {
            await TrackerClick.findOneAndUpdate(
                {
                    referCode: user.publisherRef,
                    $or: [
                        { attributedUserId: String(user.userId || user._id) },
                        { publisherUid: userPubUid },
                        { gaid: userGaid }
                    ]
                },
                {
                    $set: {
                        postbackStatus: isSuccess ? 'sent' : 'failed',
                        postbackResponseCode: responseStatus,
                        postbackResponseBody: responseBody ? responseBody.substring(0, 1000) : '',
                        postbackSentAt: sentAt
                    }
                },
                { sort: { createdAt: -1 } }
            );
        } catch (tcErr) {
            console.error('⚠️ Error updating TrackerClick with postback response:', tcErr.message);
        }

        // 2. Save log into PostbackLog
        try {
            await PostbackLog.create({
                appName: user.appName || 'Game Dost',
                userId: String(user.userId || user._id),
                txnId: `out_${Date.now()}_${Math.floor(Math.random() * 1000)}`,
                offerId: offerId,
                eventId: subEventId,
                payout: payoutCoins,
                responseStatus: responseStatus,
                status: isSuccess ? 'sent' : 'failed',
                payload: {
                    url: targetUrl,
                    publisherRef: user.publisherRef,
                    publisherUid: userPubUid,
                    gaid: userGaid
                },
                userGaid: userGaid,
                postbackResponseCode: responseStatus,
                postbackResponseBody: responseBody ? responseBody.substring(0, 1000) : '',
                responseBody: responseBody ? responseBody.substring(0, 1000) : '',
                postbackSentAt: sentAt,
                completedAt: sentAt
            });
        } catch (logErr) {
            console.error('⚠️ Error logging to PostbackLog:', logErr.message);
        }

    } catch (err) {
        console.error(`❌ Outgoing publisher postback error:`, err.message);
    }
}

module.exports = triggerOutgoingPostback;
