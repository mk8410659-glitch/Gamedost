const express = require('express');
const router = express.Router();
const connectMongo = require('../../admin/middlewares/connectMongo');
const verifyAuthToken = require('../../admin/middlewares/verifyAuthToken');
const cryptoMiddleware = require('../../admin/middlewares/cryptoMiddleware');
const antiReplayMiddleware = require('../../admin/middlewares/antiReplayMiddleware');
const botSpeedGuard = require('../../admin/middlewares/botSpeedGuard');
const rateLimiter = require('../../admin/middlewares/rateLimiter');
const promoRateLimiter = rateLimiter({
    windowMs: 60 * 1000,
    max: 10,
    keyPrefix: 'promo-limit',
    keyGenerator: (req) => req.userId || req.body?.userId || req.headers['user-id'] || 'global-promo'
});
const User = require('../../admin/models/user');
const AppData = require('../../admin/models/appData');
const RewardHistory = require('../../admin/models/rewardHistory');
const PromoCode = require('../../admin/models/promoCode');

// Helper: IST Date string
function getTodayIstDateStr() {
    const now = new Date();
    const istOffset = 5.5 * 60 * 60 * 1000;
    const istNow = new Date(now.getTime() + istOffset);
    return istNow.toISOString().split('T')[0];
}

// Security Middleware for Client APIs
const clientAuthMiddleware = (req, res, next) => {
    const clientKey = req.headers['x-api-key'];
    const authHeader = req.headers['authorization'];
    const userIdHeader = req.headers['x-user-id'] || req.headers['user-id'];
    const deviceIdHeader = req.headers['x-device-id'] || req.headers['device-id'];
    const apiKey = process.env.API_KEY;

    const hasValidKey = Boolean(clientKey && apiKey && clientKey === apiKey);
    const hasToken = Boolean(authHeader && authHeader.startsWith('Bearer '));
    const hasPayload = Boolean(req.rawPayload || req.body?.payload || req.isDecrypted);
    const hasDeviceHeaders = Boolean(userIdHeader && (deviceIdHeader || (clientKey && clientKey === apiKey)));
    const isAdmin = Boolean(req.cookies && (req.cookies.adminToken || req.cookies.admin));

    if (hasValidKey || hasToken || hasPayload || hasDeviceHeaders || isAdmin) {
        return next();
    }
    return res.status(401).json({ success: false, message: 'Unauthorized: Authentication required' });
};

const superOfferRoutes = require('./superOfferRoutes');
router.use('/super-offer', superOfferRoutes);

// 1. Streak / Daily Check-in Reward API
router.post(['/streak', '/reward/streak'], cryptoMiddleware, antiReplayMiddleware, verifyAuthToken, botSpeedGuard({ minIntervalMs: 2000, maxStrikes: 3, actionLabel: 'streak_claim' }), async (req, res) => {
    try {
        await connectMongo();
        const userId = req.userId || req.body?.userId;
        if (!userId) {
            return res.status(400).json({ success: false, message: 'User ID required' });
        }

        const user = await User.findOne({ userId });
        if (!user) {
            return res.status(404).json({ success: false, message: 'User not found' });
        }

        if (user.isGuest || user.isAnonymous) {
            return res.status(403).json({ success: false, message: 'Guest accounts cannot claim daily bonus. Please log in with Google to continue!' });
        }

        const todayIstDateStr = getTodayIstDateStr();

        // Check if user already claimed streak today
        if (user.streakClaimed) {
            return res.status(400).json({ success: false, message: 'Daily check-in already claimed today' });
        }

        // Fetch streak coins config from AppData
        const appData = await AppData.findOne({ active: true }).lean() || await AppData.findOne().lean() || {};
        const rawConfig = appData.config || appData || {};
        const streakConfig = rawConfig.streakConfig || {};
        const baseCoins = Number(streakConfig.coins ?? rawConfig.streakCoins) || 10;

        const currentStreak = Number(user.streak || 1);
        const rewardCoins = currentStreak * baseCoins;

        // 🛡️ Atomic check-and-claim in MongoDB to prevent race conditions & double-claims
        const updatedUser = await User.findOneAndUpdate(
            {
                userId,
                streakClaimed: { $ne: true },
                isGuest: { $ne: true },
                isAnonymous: { $ne: true },
                isBlocked: { $ne: true }
            },
            {
                $inc: { coins: rewardCoins, totalCoins: rewardCoins },
                $set: {
                    streakClaimed: true,
                    streak: currentStreak,
                    lastStreakDateStr: todayIstDateStr,
                    lastActiveAt: new Date()
                }
            },
            { new: true }
        );

        if (!updatedUser) {
            return res.status(400).json({ success: false, message: 'Daily check-in already claimed today or account restricted' });
        }

        // Log Reward History
        const orderId = `streak_${userId}_${todayIstDateStr}`;
        await RewardHistory.updateOne(
            { orderId },
            {
                $setOnInsert: {
                    appName: appData.appName || '',
                    userId,
                    provider: 'Daily Check-in',
                    coins: rewardCoins,
                    orderId,
                    timestamp: new Date()
                }
            },
            { upsert: true }
        ).catch(() => {});

        // Track Daily Challenge for Daily Check-in
        const { trackDailyChallengeProgress } = require('./dailyChallengeApiRoutes');
        trackDailyChallengeProgress(userId, 'daily_checkin', 1);

        return res.json({
            success: true,
            message: `Successfully claimed ${rewardCoins} coins!`,
            coins: rewardCoins,
            userCoins: updatedUser.coins,
            streak: updatedUser.streak,
            streakClaimed: true
        });
    } catch (err) {
        console.error('❌ Error claiming streak reward:', err);
        return res.status(500).json({ success: false, message: 'Failed to claim daily check-in reward' });
    }
});





// 4. Promo Code Reward API
router.post(['/promo-code', '/reward/promo-code'], cryptoMiddleware, verifyAuthToken, promoRateLimiter, botSpeedGuard({ minIntervalMs: 2000, maxStrikes: 3, actionLabel: 'promo_claim' }), async (req, res) => {
    try {
        await connectMongo();
        const userId = String(req.userId || req.body?.userId || req.headers['x-user-id'] || req.headers['user-id'] || '').trim();
        const promoCodeInput = String(req.body?.code || req.body?.promoCode || '').trim().toUpperCase();

        if (!userId || !promoCodeInput) {
            return res.status(200).json({ success: false, message: 'Promo code required' });
        }

        let user = await User.findOne({ userId });
        if (!user) {
            user = await User.findOne({ $or: [{ userId }, { firebaseUid: userId }] });
        }
        if (!user) {
            return res.status(200).json({ success: false, message: 'User not found' });
        }

        if (user.isGuest || user.isAnonymous) {
            return res.status(200).json({ success: false, message: 'Guest accounts cannot redeem promo codes. Please log in with Google to continue!' });
        }

        const promoDoc = await PromoCode.findOne({ 
            code: { $regex: new RegExp(`^${promoCodeInput.replace(/[-\/\\^$*+?.()|[\]{}]/g, '\\$&')}$`, 'i') }
        });

        if (!promoDoc) {
            return res.status(200).json({ success: false, message: 'Invalid promo code' });
        }

        const orderId = `promo_${promoCodeInput}_${userId}`;
        if (promoDoc.active === false) {
            return res.status(200).json({ success: false, message: 'Expired promo code' });
        }
        if (promoDoc.expiresAt && new Date(promoDoc.expiresAt).getTime() <= Date.now()) {
            return res.status(200).json({ success: false, message: 'Expired promo code' });
        }

        // Check if user already claimed
        if (Array.isArray(promoDoc.usedUsers) && promoDoc.usedUsers.includes(userId)) {
            return res.status(200).json({ success: false, message: 'You have already claimed this promo code!' });
        }

        const maxRedemptions = Number(promoDoc.maxRedemptions !== undefined ? promoDoc.maxRedemptions : (promoDoc.maxUses || 0));
        if (maxRedemptions > 0 && ((promoDoc.redeemedCount || 0) >= maxRedemptions || (promoDoc.currentUses || 0) >= maxRedemptions)) {
            return res.status(200).json({ success: false, message: 'Promo code limit reached or expired' });
        }

        // 🚀 If Install & Timer Verification is required:
        const isClaimAfterInstall = req.body?.claimAfterInstall === true || req.body?.claimAfterInstall === 'true' || req.body?.isCompleted === true;
        if (promoDoc.installRequired === true && !isClaimAfterInstall) {
            return res.json({
                success: true,
                installRequired: true,
                code: promoDoc.code,
                reward: Number(promoDoc.reward !== undefined ? promoDoc.reward : (promoDoc.coins || 0)),
                timerSeconds: Number(promoDoc.timerSeconds !== undefined ? promoDoc.timerSeconds : 30),
                targetPackage: String(promoDoc.targetPackage || '').trim(),
                installUrl: String(promoDoc.installUrl || '').trim(),
                enable2x: promoDoc.enable2x === true,
                adProvider: String(promoDoc.adProvider || 'rewarded').trim().toLowerCase(),
                instructions: String(promoDoc.instructions || '').trim(),
                message: 'Install verification required to unlock reward'
            });
        }

        // 🛡️ Atomic promo code lock & limit enforcement
        const promoLockQuery = {
            _id: promoDoc._id,
            active: { $ne: false },
            usedUsers: { $ne: userId },
            $and: [
                { $or: [{ expiresAt: null }, { expiresAt: { $exists: false } }, { expiresAt: { $gt: new Date() } }] }
            ]
        };
        if (maxRedemptions > 0) {
            promoLockQuery.$or = [
                { redeemedCount: { $lt: maxRedemptions } },
                { currentUses: { $lt: maxRedemptions } },
                { redeemedCount: { $exists: false } }
            ];
        }

        const updatedPromo = await PromoCode.findOneAndUpdate(
            promoLockQuery,
            {
                $addToSet: { usedUsers: userId },
                $inc: { redeemedCount: 1, currentUses: 1 }
            },
            { new: true }
        );

        if (!updatedPromo) {
            return res.status(200).json({ success: false, message: 'Promo code limit reached or already claimed' });
        }

        if (maxRedemptions > 0 && (updatedPromo.redeemedCount >= maxRedemptions || updatedPromo.currentUses >= maxRedemptions)) {
            await PromoCode.updateOne({ _id: promoDoc._id }, { $set: { active: false } }).catch(() => {});
        }

        const rewardCoins = Number(promoDoc.reward !== undefined ? promoDoc.reward : (promoDoc.coins || 0));

        // Credit user atomically
        const updatedUser = await User.findOneAndUpdate(
            { userId: user.userId },
            {
                $inc: { coins: rewardCoins, totalCoins: rewardCoins },
                $set: { lastActiveAt: new Date() }
            },
            { new: true }
        );

        await RewardHistory.create({
            appName: user.appName || '',
            userId,
            provider: promoDoc.installRequired ? 'Promo Code (App Install)' : 'Promo Code',
            coins: rewardCoins,
            orderId,
            timestamp: new Date()
        }).catch(() => {});

        return res.json({
            success: true,
            installRequired: false,
            message: `🎉 Redeemed ${rewardCoins} coins with promo code ${promoCodeInput}!`,
            coins: rewardCoins,
            userCoins: updatedUser ? updatedUser.coins : (Number(user.coins) || 0) + rewardCoins
        });
    } catch (err) {
        console.error('❌ Error redeeming promo code:', err);
        return res.status(500).json({ success: false, message: 'Failed to redeem promo code' });
    }
});

// 4.05 Claim 2X Promo Code Bonus from Rewarded Ad
router.post(['/promo-code/double-reward', '/reward/promo-code-2x'], cryptoMiddleware, verifyAuthToken, botSpeedGuard({ minIntervalMs: 2000, maxStrikes: 3, actionLabel: 'promo_2x_claim' }), async (req, res) => {
    try {
        await connectMongo();
        const userId = String(req.userId || req.body?.userId || req.headers['x-user-id'] || '').trim();
        const promoCodeInput = String(req.body?.code || req.body?.promoCode || '').trim().toUpperCase();
        const claimedCoins = Math.max(0, parseInt(req.body?.coins, 10) || 0);

        if (!userId || !promoCodeInput || claimedCoins <= 0) {
            return res.status(200).json({ success: false, message: 'Invalid 2X reward request' });
        }

        let user = await User.findOne({ userId });
        if (!user) user = await User.findOne({ $or: [{ userId }, { firebaseUid: userId }] });
        if (!user) {
            return res.status(200).json({ success: false, message: 'User not found' });
        }

        const doubleOrderId = `promo_2x_${promoCodeInput}_${userId}`;
        const alreadyClaimed = await RewardHistory.findOne({ orderId: doubleOrderId });
        if (alreadyClaimed) {
            return res.status(200).json({ success: false, message: '2X bonus already claimed for this promo code' });
        }

        // Credit user double bonus
        const updatedUser = await User.findOneAndUpdate(
            { userId: user.userId },
            {
                $inc: { coins: claimedCoins, totalCoins: claimedCoins },
                $set: { lastActiveAt: new Date() }
            },
            { new: true }
        );

        await RewardHistory.create({
            appName: user.appName || '',
            userId,
            provider: 'Promo Code 2X Bonus',
            coins: claimedCoins,
            orderId: doubleOrderId,
            timestamp: new Date()
        }).catch(() => {});

        return res.json({
            success: true,
            message: `🎉 Successfully earned 2X bonus of ${claimedCoins} coins!`,
            bonusCoins: claimedCoins,
            userCoins: updatedUser ? updatedUser.coins : (Number(user.coins) || 0) + claimedCoins
        });
    } catch (err) {
        console.error('❌ Error in 2X promo code reward:', err);
        return res.status(500).json({ success: false, message: 'Failed to process 2X reward' });
    }
});

// 4.1 Get Recent Promo Code Redemptions API (Only Current User's Redemptions)
router.all(['/promo-code/recent', '/getRecentPromoRedemptions'], async (req, res) => {
    try {
        await connectMongo();
        const userId = String(req.query?.userId || req.headers['x-user-id'] || req.headers['user-id'] || req.body?.userId || '').trim();

        const query = {
            provider: { $regex: /promo/i }
        };

        // Filter strictly to current user's redemptions
        if (userId) {
            let userIds = [userId];
            try {
                const User = require('../../admin/models/user');
                const userDoc = await User.findOne({
                    $or: [{ userId }, { firebaseUid: userId }]
                }).lean();
                if (userDoc) {
                    if (userDoc.userId) userIds.push(userDoc.userId);
                    if (userDoc.firebaseUid) userIds.push(userDoc.firebaseUid);
                }
            } catch (_) {}
            userIds = [...new Set(userIds.filter(Boolean))];
            query.userId = userIds.length === 1 ? userIds[0] : { $in: userIds };
        }

        const recentRecords = await RewardHistory.find(query)
            .sort({ timestamp: -1, createdAt: -1 })
            .limit(25)
            .lean();

        if (recentRecords && recentRecords.length > 0) {
            const formatted = recentRecords.map((r, idx) => {
                // Extract actual promo code name from orderId (e.g. promo_WELCOME_userId or promo_2x_WELCOME_userId)
                let codeName = '';
                if (r.orderId) {
                    if (r.orderId.startsWith('promo_2x_')) {
                        const parts = r.orderId.split('_');
                        codeName = parts[2] ? `${parts[2]} (2X)` : '2X BONUS';
                    } else if (r.orderId.startsWith('promo_')) {
                        const parts = r.orderId.split('_');
                        codeName = parts[1] || '';
                    }
                }
                if (!codeName) {
                    codeName = (r.provider && r.provider !== 'Promo Code') ? r.provider : 'PROMO CODE';
                }

                const recDate = r.timestamp || r.createdAt || new Date();
                const d = new Date(recDate);
                const day = String(d.getDate()).padStart(2, '0');
                const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
                const month = months[d.getMonth()] || 'Oct';
                const year = d.getFullYear();
                const dateStr = `${day} ${month} ${year}`;

                return {
                    id: String(r._id || `promo_${idx}`),
                    code: codeName.toUpperCase(),
                    userId: String(r.userId || userId),
                    date: `Redeemed on ${dateStr}`,
                    coins: Number(r.coins) || 0,
                    timestamp: recDate,
                };
            });
            return res.json({ success: true, data: formatted });
        }

        return res.json({ success: true, data: [] });
    } catch (err) {
        console.error('Error fetching user promo redemptions:', err);
        return res.status(500).json({ success: false, message: 'Server error' });
    }
});

// 5. Get Reward History API
router.all(['/get-reward-history', '/history', '/reward/history'], clientAuthMiddleware, async (req, res) => {
    try {
        const userId = String(req.query?.userId || req.headers['user-id'] || req.headers['x-user-id'] || req.body?.userId || '').trim();
        const limit = Math.min(Number(req.query?.limit) || 150, 300);
        const skip = Number(req.query?.skip) || 0;

        if (!userId) {
            return res.status(400).json({ success: false, message: 'userId is required' });
        }

        await connectMongo();

        const cleanUid = String(userId).trim();
        const history = await RewardHistory.find({
            userId: cleanUid,
            $and: [
                { rewardType: { $nin: ['gem', 'refund'] } },
                { coins: { $ne: 0 } },
                { provider: { $not: /refund/i } }
            ]
        })
            .sort({ timestamp: -1 })
            .skip(skip)
            .limit(limit)
            .lean();

        const formattedHistory = (history || []).map(item => {
            if (item.provider === 'Super Offer Step 1 Install' || item.provider === 'Super Offer Install') {
                return { ...item, provider: 'Super Offer Task' };
            }
            return item;
        });

        return res.status(200).json({ success: true, data: formattedHistory });
    } catch (err) {
        console.error('❌ Error getting reward history:', err);
        return res.status(500).json({ success: false, message: 'Failed to get reward history' });
    }
});

// 6. Social Follow Reward API
router.post(['/follow', '/reward/follow'], cryptoMiddleware, verifyAuthToken, botSpeedGuard({ minIntervalMs: 2000, maxStrikes: 3, actionLabel: 'follow_claim' }), async (req, res) => {
    try {
        await connectMongo();
        const userId = String(req.userId || req.body?.userId || req.headers['x-user-id'] || req.headers['user-id'] || '').trim();
        const tag = String(req.body?.tag || '').trim().toLowerCase();

        if (!userId || !tag) {
            return res.status(200).json({ success: false, message: 'User ID and social tag required' });
        }

        let user = await User.findOne({ userId }).lean();
        if (!user) {
            user = await User.findOne({ $or: [{ userId }, { firebaseUid: userId }] }).lean();
        }
        if (!user) {
            return res.status(200).json({ success: false, message: 'User not found' });
        }

        if (user.isGuest === true || user.isAnonymous === true) {
            return res.status(200).json({ success: false, message: 'Guest accounts cannot claim social follow rewards. Please log in with Google to continue!' });
        }

        // Fetch followCoins config from AppData
        const appData = await AppData.findOne({ active: true }).lean() || await AppData.findOne().lean() || {};
        const rawConfig = appData.config || appData || {};
        const followCoins = Number(rawConfig.followCoins || appData.followCoins || 50);

        // 🛡️ Atomic Follow Reward Claim (Prevent Double Click and Guest Exploits)
        const updatedUser = await User.findOneAndUpdate(
            {
                userId: user.userId,
                socialFollowed: { $ne: tag },
                isGuest: { $ne: true },
                isAnonymous: { $ne: true }
            },
            {
                $addToSet: { socialFollowed: tag },
                $inc: { coins: followCoins, totalCoins: followCoins },
                $set: { lastActiveAt: new Date() }
            },
            { new: true }
        );

        if (!updatedUser) {
            return res.status(200).json({ success: false, message: 'Already followed or account restricted' });
        }

        const orderId = `follow_${tag}_${userId}`;
        await RewardHistory.create({
            appName: user.appName || '',
            userId,
            provider: `Follow ${tag.toUpperCase()}`,
            coins: followCoins,
            orderId,
            timestamp: new Date()
        }).catch(() => {});

        return res.json({
            success: true,
            message: `Earned ${followCoins} coins for following ${tag.toUpperCase()}!`,
            coins: followCoins,
            userCoins: updatedUser.coins
        });
    } catch (err) {
        console.error('❌ Error claiming follow reward:', err);
        return res.status(500).json({ success: false, message: 'Failed to claim follow reward' });
    }
});

module.exports = router;
