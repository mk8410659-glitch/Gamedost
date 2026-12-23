const express = require('express');
const router = express.Router();
const crypto = require('crypto');
const connectMongo = require('../../admin/middlewares/connectMongo');
const IncomingPromo = require('../../admin/models/incomingPromo');
const PublisherPostback = require('../../admin/models/publisherPostback');
const TrackerClick = require('../../admin/models/trackerClick');
const User = require('../../admin/models/user');
const RewardHistory = require('../../admin/models/rewardHistory');
const PostbackLog = require('../../admin/models/postbackLogs');

// helper to verify sha256 hash signature
function verifySignature(raw, secret, sig) {
    if (!sig) return false;
    const computed = crypto.createHash('sha256').update(raw).digest('hex');
    return computed.toLowerCase() === String(sig).trim().toLowerCase();
}

function getClientIp(req) {
    const forwarded = req.headers['x-forwarded-for'];
    if (forwarded) {
        return forwarded.split(',')[0].trim();
    }
    return req.socket?.remoteAddress || req.ip || '';
}

// ----------------------------------------------------------------------------------
// 1. INCOMING S2S PROMO POSTBACK ENDPOINTS (GET & POST)
// ----------------------------------------------------------------------------------
const incomingPromoPaths = [
    '/api/postback/incoming-promo',
    '/incoming-promo',
    '/postback/incoming-promo',
    '/api/incoming-promo'
];

router.all(incomingPromoPaths, async (req, res) => {
    try {
        await connectMongo();
        const params = { ...req.query, ...req.body };
        const tracker_code = String(params.tracker_code || params.tracker || params.refer_code || '').trim();
        const user_id = String(params.user_id || params.userId || params.uid || '').trim();
        const event = String(params.event || params.offer_id || params.eventId || '').trim();
        const sig = String(params.sig || params.signature || '').trim();
        const rawPayout = params.payout !== undefined ? params.payout : (params.coins !== undefined ? params.coins : null);

        if (!tracker_code || !user_id || !event || !sig) {
            await PostbackLog.create({
                appName: 'Game Dost',
                userId: user_id || 'unknown',
                txnId: `promo_err_${Date.now()}_${Math.floor(Math.random() * 1000)}`,
                offerId: tracker_code || 'unknown',
                eventId: event || '',
                payout: 0,
                responseStatus: 400,
                status: 'failed',
                payload: { ...params, error: 'Missing required parameters' },
                completedAt: new Date()
            }).catch(() => { });
            return res.status(400).json({ success: false, message: 'Missing required parameters (tracker_code, user_id, event, sig)' });
        }

        const promo = await IncomingPromo.findOne({ trackerCode: tracker_code, isActive: true });
        if (!promo) {
            await PostbackLog.create({
                appName: 'Game Dost',
                userId: user_id,
                txnId: `promo_err_${Date.now()}_${Math.floor(Math.random() * 1000)}`,
                offerId: tracker_code,
                eventId: event,
                payout: 0,
                responseStatus: 404,
                status: 'failed',
                payload: { ...params, error: 'Active promo configuration not found' },
                completedAt: new Date()
            }).catch(() => { });
            return res.status(404).json({ success: false, message: 'Active promo configuration not found for tracker: ' + tracker_code });
        }

        // Verify signature: sha256(secretKey:user_id:event)
        const rawString = `${promo.secretKey}:${user_id}:${event}`;
        if (!verifySignature(rawString, promo.secretKey, sig)) {
            await PostbackLog.create({
                appName: 'Game Dost',
                userId: user_id,
                txnId: `promo_err_${Date.now()}_${Math.floor(Math.random() * 1000)}`,
                offerId: tracker_code,
                eventId: event,
                payout: 0,
                responseStatus: 403,
                status: 'failed',
                payload: { ...params, error: 'Invalid signature' },
                completedAt: new Date()
            }).catch(() => { });
            return res.status(403).json({ success: false, message: 'Invalid signature' });
        }

        // Anti-Duplicate Order ID check
        const orderId = `promo_${tracker_code.toLowerCase()}_${user_id}_${event.toLowerCase()}`;
        const existingReward = await RewardHistory.findOne({
            $or: [
                { orderId: orderId },
                { userId: user_id, provider: 'Offer Games', orderId: orderId }
            ]
        });

        if (existingReward) {
            await PostbackLog.create({
                appName: 'Game Dost',
                userId: user_id,
                txnId: orderId,
                offerId: tracker_code,
                eventId: event,
                payout: 0,
                responseStatus: 200,
                status: 'alreadyProcessed',
                payload: { ...params, note: 'Already processed previously' },
                completedAt: new Date()
            }).catch(() => { });
            return res.status(200).json({
                success: true,
                message: 'Already credited',
                alreadyProcessed: true,
                orderId
            });
        }

        // Find user
        const user = await User.findOne({ userId: user_id });
        if (!user) {
            await PostbackLog.create({
                appName: 'Game Dost',
                userId: user_id,
                txnId: `promo_err_${Date.now()}_${Math.floor(Math.random() * 1000)}`,
                offerId: tracker_code,
                eventId: event,
                payout: 0,
                responseStatus: 404,
                status: 'failed',
                payload: { ...params, error: 'User not found in Game Dost' },
                completedAt: new Date()
            }).catch(() => { });
            return res.status(404).json({ success: false, message: 'User not found' });
        }

        // Determine reward coins
        let coins = 0;
        if (rawPayout !== null && rawPayout !== undefined && !Number.isNaN(Number(rawPayout)) && Number(rawPayout) > 0) {
            coins = Number(rawPayout);
        } else {
            const eventReward = (promo.events || []).find(e => e.eventId === event);
            if (eventReward && Number(eventReward.coins) > 0) {
                coins = Number(eventReward.coins);
            }
        }

        if (coins <= 0) {
            await PostbackLog.create({
                appName: user.appName || 'Game Dost',
                userId: user_id,
                txnId: `promo_err_${Date.now()}_${Math.floor(Math.random() * 1000)}`,
                offerId: tracker_code,
                eventId: event,
                payout: 0,
                responseStatus: 400,
                status: 'failed',
                payload: { ...params, error: 'Mapped event reward not found or zero coins' },
                completedAt: new Date()
            }).catch(() => { });
            return res.status(400).json({ success: false, message: 'Mapped event reward not found or zero coins configured' });
        }

        // Add coins to user wallet
        user.coins = (Number(user.coins) || 0) + coins;
        user.totalCoins = (Number(user.totalCoins) || 0) + coins;
        await user.save();

        // Send OneSignal push notification
        try {
            const { sendNotificationViaApi } = require('../../admin/middlewares/send-notification-api');
            sendNotificationViaApi({
                title: 'Coins Credited! 🎉',
                body: `You received ${coins} coins for completing ${event || 'promo task'}.`,
                userId: user_id
            }).catch(e => console.error('⚠️ OneSignal promo push error:', e.message));
        } catch (pushErr) {
            console.error('⚠️ OneSignal import error in promo route:', pushErr.message);
        }

        // Resolve matching Daily Task offerId for clean attribution
        let matchedOfferId = promo.offerId || '';
        if (!matchedOfferId && tracker_code) {
            try {
                const DailyTask = require('../../admin/models/dailyTask');
                const matchedTask = await DailyTask.findOne({
                    $or: [
                        { redirectionUrl: { $regex: `tracker=${tracker_code}`, $options: 'i' } },
                        { redirectionUrl: { $regex: `tracker_code=${tracker_code}`, $options: 'i' } },
                        { redirectionUrl: { $regex: `refer_code=${tracker_code}`, $options: 'i' } }
                    ]
                }).lean();
                if (matchedTask && matchedTask.offerId) {
                    matchedOfferId = matchedTask.offerId;
                }
            } catch (_) { }
        }
        if (!matchedOfferId) {
            matchedOfferId = event;
        }

        // Create RewardHistory entry (tag MUST be "Offer Games")
        const transactionId = `txn_${Date.now()}_${Math.floor(Math.random() * 1000)}`;
        await RewardHistory.create({
            appName: user.appName || 'Game Dost',
            userId: user_id,
            provider: 'Offer Games',
            coins: coins,
            rewardType: 'coin',
            orderId: orderId,
            offerId: matchedOfferId,
            eventId: event,
            transId: transactionId,
            timestamp: new Date()
        }).catch(err => console.error("⚠️ RewardHistory create warning:", err.message));

        // Save PostbackLogs entry
        await PostbackLog.create({
            appName: (user.appName || 'gamedost').toLowerCase().replace(/\s/g, ''),
            userId: user_id,
            txnId: orderId,
            offerId: matchedOfferId,
            eventId: event,
            payout: coins,
            responseStatus: 200,
            status: 'credited',
            payload: params,
            completedAt: new Date()
        }).catch(logErr => console.error('❌ PostbackLog create warning:', logErr.message));

        // Increment DailyTask postback counter
        if (matchedOfferId) {
            try {
                const DailyTask = require('../../admin/models/dailyTask');
                await DailyTask.updateOne(
                    { offerId: matchedOfferId },
                    {
                        $inc: {
                            postbackCount: 1,
                            dailyCapCount: 1,
                        },
                    }
                );
                const cacheService = require('../../services/cacheService');
                await cacheService.delPattern('tasks:daily:*').catch(() => {});
            } catch (dtErr) {
                console.error("⚠️ DailyTask counter update warning:", dtErr.message);
            }
        }

        return res.json({
            success: true,
            message: 'Coins credited successfully via promo postback',
            coins,
            orderId
        });
    } catch (err) {
        console.error('🔥 Error in incoming-promo postback:', err);
        return res.status(500).json({ success: false, message: 'Internal Server Error' });
    }
});

// ----------------------------------------------------------------------------------
// 2. INCOMING TASK POSTBACK ENDPOINTS (GET & POST)
// ----------------------------------------------------------------------------------
const incomingTaskPaths = [
    '/api/postback/incoming-task',
    '/incoming-task',
    '/postback/incoming-task',
    '/api/incoming-task'
];

router.all(incomingTaskPaths, async (req, res) => {
    try {
        await connectMongo();
        const params = { ...req.query, ...req.body };
        const user_id = String(params.user_id || params.userId || '').trim();
        const offer_id = String(params.offer_id || params.offerId || '').trim();
        const coins = Number(params.coins || params.payout || 0);
        const eventId = String(params.eventId || params.event_id || '').trim();
        const sig = String(params.sig || params.signature || '').trim();
        const refer_code = String(params.refer_code || params.tracker_code || params.tracker || '').trim();

        if (!user_id || !offer_id || coins <= 0 || !sig || !refer_code) {
            return res.status(400).json({ success: false, message: 'Missing required parameters' });
        }

        const publisher = await PublisherPostback.findOne({ referCode: refer_code, isActive: true });
        if (!publisher) {
            return res.status(404).json({ success: false, message: 'Active publisher configuration not found' });
        }

        // Verify signature: sha256(secretKey:user_id:offer_id:coins:eventId)
        const rawString = `${publisher.secretKey}:${user_id}:${offer_id}:${coins}:${eventId}`;
        if (!verifySignature(rawString, publisher.secretKey, sig)) {
            return res.status(403).json({ success: false, message: 'Invalid signature' });
        }

        // Anti-Duplicate check
        const orderId = `promo_${refer_code.toLowerCase()}_${user_id}_${offer_id.toLowerCase()}${eventId ? '_' + eventId.toLowerCase() : ''}`;
        const existingReward = await RewardHistory.findOne({
            $or: [
                { orderId: orderId },
                { userId: user_id, provider: 'Offer Games', orderId: orderId }
            ]
        });

        if (existingReward) {
            return res.status(200).json({
                success: true,
                message: 'Already credited',
                alreadyProcessed: true,
                orderId
            });
        }

        // Find user
        const user = await User.findOne({ userId: user_id });
        if (!user) {
            return res.status(404).json({ success: false, message: 'User not found' });
        }

        // Credit coins
        user.coins = (Number(user.coins) || 0) + coins;
        user.totalCoins = (Number(user.totalCoins) || 0) + coins;
        await user.save();

        // Send push notification
        try {
            const { sendNotificationViaApi } = require('../../admin/middlewares/send-notification-api');
            sendNotificationViaApi({
                title: 'Coins Credited! 🎉',
                body: `You received ${coins} coins for completing ${offer_id || 'task'}.`,
                userId: user_id
            }).catch(e => console.error('⚠️ OneSignal task push error:', e.message));
        } catch (pushErr) {
            console.error('⚠️ OneSignal import error in task route:', pushErr.message);
        }

        // Create reward history (tag MUST be "Offer Games")
        const transactionId = `txn_${Date.now()}_${Math.floor(Math.random() * 1000)}`;
        await RewardHistory.create({
            appName: user.appName || 'Game Dost',
            userId: user_id,
            provider: 'Offer Games',
            coins: coins,
            rewardType: 'coin',
            orderId: orderId,
            offerId: offer_id,
            eventId: eventId,
            transId: transactionId,
            timestamp: new Date()
        }).catch(err => console.error("⚠️ RewardHistory create warning:", err.message));

        // Save PostbackLogs entry
        await PostbackLog.create({
            appName: (user.appName || 'gamedost').toLowerCase().replace(/\s/g, ''),
            userId: user_id,
            txnId: orderId,
            offerId: offer_id,
            eventId: eventId,
            payout: coins,
            responseStatus: 200,
            status: 'credited',
            payload: params,
            completedAt: new Date()
        }).catch(logErr => console.error('❌ PostbackLog create warning:', logErr.message));

        // Increment DailyTask postback counter
        if (offer_id) {
            try {
                const DailyTask = require('../../admin/models/dailyTask');
                await DailyTask.updateOne(
                    { offerId: offer_id },
                    {
                        $inc: {
                            postbackCount: 1,
                            dailyCapCount: 1,
                        },
                    }
                );
                const cacheService = require('../../services/cacheService');
                await cacheService.delPattern('tasks:daily:*').catch(() => {});
            } catch (dtErr) {
                console.error("⚠️ DailyTask counter update warning:", dtErr.message);
            }
        }

        return res.json({
            success: true,
            message: 'Coins credited successfully via publisher task postback',
            coins,
            orderId
        });
    } catch (err) {
        console.error('🔥 Error in incoming-task postback:', err);
        return res.status(500).json({ success: false, message: 'Internal Server Error' });
    }
});

// ----------------------------------------------------------------------------------
// 3. OUTGOING CLICK TRACKING & PLAY STORE REDIRECTION (/track-click & /api/track-click)
// ----------------------------------------------------------------------------------
const trackClickPaths = [
    '/track-click',
    '/api/track-click'
];

router.all(trackClickPaths, async (req, res) => {
    try {
        await connectMongo();
        const params = { ...req.query, ...req.body };
        const tracker = String(params.tracker || params.referCode || params.refer_code || '').trim();
        const uid = String(params.uid || params.publisherUid || params.user_id || '').trim();
        const gaid = String(params.gaid || '').trim();
        const clientIp = getClientIp(req);

        if (tracker || gaid || uid) {
            try {
                await TrackerClick.create({
                    referCode: tracker,
                    publisherUid: uid,
                    gaid: gaid,
                    ip: clientIp,
                    status: 'pending'
                });
                console.log(`📌 Click recorded: tracker=${tracker}, uid=${uid}, gaid=${gaid}, ip=${clientIp}`);
            } catch (clickErr) {
                console.error('⚠️ TrackerClick save error:', clickErr.message);
            }
        }

        // Determine destination package name
        let targetPkg = process.env.PACKAGE_NAME || 'com.gamedost.game';
        if (tracker) {
            const pub = await PublisherPostback.findOne({ referCode: tracker, isActive: true }).lean();
            if (pub && pub.packageId && pub.packageId.trim() !== '') {
                targetPkg = pub.packageId.trim();
            }
        }

        // Build Google Play Store URL with install referrer
        const referrerString = `publisherRef=${encodeURIComponent(tracker)}&publisherUid=${encodeURIComponent(uid)}&gaid=${encodeURIComponent(gaid)}`;
        const playStoreUrl = `https://play.google.com/store/apps/details?id=${targetPkg}&referrer=${encodeURIComponent(referrerString)}`;

        return res.redirect(302, playStoreUrl);
    } catch (err) {
        console.error('🔥 Error in track-click redirect:', err);
        const fallbackPkg = process.env.PACKAGE_NAME || 'com.gamedost.game';
        return res.redirect(302, `https://play.google.com/store/apps/details?id=${fallbackPkg}`);
    }
});

module.exports = router;
