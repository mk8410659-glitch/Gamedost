const express = require('express');
const router = express.Router();
const { DateTime } = require('luxon');
const connectMongo = require('../../admin/middlewares/connectMongo');
const User = require('../../admin/models/user');
const Promoter = require('../../admin/models/promoter');
const RewardHistory = require('../../admin/models/rewardHistory');
const cacheService = require('../../services/cacheService');

// Exclude non-task bonuses & refunds from Coins Leaderboard
const EXCLUDED_BONUS_PROVIDER_REGEX = /signup|sign up|admin bonus|bonus by admin|added by admin|referral|referrer|battle refund/i;
const MAX_APP_LEADERBOARD_RANKS = 100;
const inflightLeaderboardBuilds = new Map();

// Helper to get active 24-hour cycle window (Rolling last 24 hours)
function getCycleStartDate() {
    return new Date(Date.now() - 24 * 60 * 60 * 1000);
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
    const hasDeviceHeaders = Boolean(userIdHeader && deviceIdHeader);
    const isAdmin = Boolean(req.cookies && (req.cookies.adminToken || req.cookies.admin));

    if (hasValidKey || hasToken || hasPayload || hasDeviceHeaders || isAdmin) {
        return next();
    }
    return res.status(401).json({ success: false, message: 'Unauthorized: Authentication required' });
};

// Get Leaderboard Top Users API (Daily 24h Cycle Window)
router.all('/top', clientAuthMiddleware, async (req, res) => {
    try {
        await connectMongo();

        const requestedType = (
            req.body?.docId ||
            req.body?.type ||
            req.query?.docId ||
            req.query?.type ||
            'coinsBased'
        ).toString().trim();

        const reqUserId = String(
            req.body?.userId ||
            req.query?.userId ||
            req.headers['x-user-id'] ||
            req.headers['user-id'] ||
            ''
        ).trim();

        const cycleStartDate = getCycleStartDate();
        const cycleStartISO = cycleStartDate.toISOString();

        const computeMyStats = async (basePayload) => {
            if (!reqUserId) return { coins: 0, referrals: 0 };
            let myCoins = 0;
            let myReferrals = 0;
            try {
                const coinsEntry = (basePayload.coinsLeaderboard || []).find(item => item.userId === reqUserId);
                if (coinsEntry) {
                    myCoins = Number(coinsEntry.totalCoins) || 0;
                } else {
                    const myCoinAgg = await RewardHistory.aggregate([
                        {
                            $match: {
                                userId: reqUserId,
                                timestamp: { $gte: cycleStartDate },
                                coins: { $gt: 0 },
                                provider: { $not: EXCLUDED_BONUS_PROVIDER_REGEX }
                            }
                        },
                        { $group: { _id: null, totalCoins: { $sum: '$coins' } } }
                    ]);
                    myCoins = Number(myCoinAgg[0]?.totalCoins) || 0;
                }

                const refEntry = (basePayload.referralLeaderboard || []).find(item => item.userId === reqUserId);
                if (refEntry) {
                    myReferrals = Number(refEntry.totalReferrals) || 0;
                } else {
                    const me = await User.findOne({ userId: reqUserId }).select('userId referralCode').lean();
                    const refKeys = [reqUserId, me?.referralCode].map(v => String(v || '').trim()).filter(Boolean);
                    if (refKeys.length > 0) {
                        myReferrals = await User.countDocuments({
                            referredBy: { $in: refKeys },
                            createdAt: { $gte: cycleStartDate },
                            isGuest: { $ne: true },
                            isAnonymous: { $ne: true },
                            isBlocked: { $ne: true },
                            account_deleted: { $ne: true }
                        });
                    }
                }
            } catch (_) {}
            return { coins: myCoins, referrals: myReferrals };
        };

        const cacheKey = `leaderboard:coins:v4:${requestedType}`;
        const cached = await cacheService.get(cacheKey);
        if (cached) {
            const myStats = await computeMyStats(cached);
            return res.json({ ...cached, myStats });
        }

        // Single-flight lock: coalesce concurrent cache-miss rebuilds into 1 query
        let buildPromise = inflightLeaderboardBuilds.get(cacheKey);
        if (!buildPromise) {
            buildPromise = (async () => {

        // Collect all Promoter userIds & referralCodes so Promoters never appear on App Leaderboard
        const excludedPromoterUserIds = new Set();
        const excludedPromoterRefKeys = new Set(['Google Ads', 'Organic', 'Welcome', 'Direct', 'None', 'null', 'undefined']);

        try {
            const promoterDocs = await Promoter.find({}).select('userId').lean();
            const rawPromoterUids = [...new Set(
                promoterDocs.map(p => String(p.userId || '').trim()).filter(Boolean)
            )];
            rawPromoterUids.forEach(uid => {
                excludedPromoterUserIds.add(uid);
                excludedPromoterRefKeys.add(uid);
            });

            const promoterUsers = await User.find({
                $or: [
                    ...(rawPromoterUids.length > 0 ? [{ userId: { $in: rawPromoterUids } }] : []),
                    { isPromoter: true },
                    { userId: /^creator_/i },
                    { email: /@creator\.zodplaygames\.com$/i }
                ]
            }).select('userId referralCode').lean();

            promoterUsers.forEach(pu => {
                if (pu.userId) {
                    const uid = String(pu.userId).trim();
                    excludedPromoterUserIds.add(uid);
                    excludedPromoterRefKeys.add(uid);
                }
                if (pu.referralCode) {
                    excludedPromoterRefKeys.add(String(pu.referralCode).trim());
                }
            });
        } catch (promoErr) {
            console.error('⚠️ Promoter exclusion lookup warning:', promoErr);
        }

        const excludedUidList = Array.from(excludedPromoterUserIds);
        const excludedRefKeyList = Array.from(excludedPromoterRefKeys);

        // 1. Fetch Top Coins Earners in Current 24-Hour Cycle (RewardHistory - Real Task Earnings Only)
        let topCoinsUsers = [];
        const seenCoinsUserIds = new Set();

        try {
            const coinRewards = await RewardHistory.aggregate([
                {
                    $match: {
                        timestamp: { $gte: cycleStartDate },
                        coins: { $gt: 0 }
                    }
                },
                {
                    $match: {
                        userId: {
                            $exists: true,
                            $type: 'string',
                            $ne: '',
                            $not: /^creator_/i,
                            ...(excludedUidList.length > 0 ? { $nin: excludedUidList } : {})
                        },
                        provider: { $not: EXCLUDED_BONUS_PROVIDER_REGEX }
                    }
                },
                {
                    $group: {
                        _id: "$userId",
                        totalCoins: { $sum: "$coins" }
                    }
                },
                {
                    $match: {
                        totalCoins: { $gt: 0 }
                    }
                },
                {
                    $sort: { totalCoins: -1 }
                },
                {
                    $limit: 120
                }
            ]);

            if (coinRewards && coinRewards.length > 0) {
                const userIds = coinRewards.map(r => String(r._id).trim()).filter(Boolean);
                const users = await User.find({
                    userId: { $in: userIds },
                    isBlocked: { $ne: true },
                    account_deleted: { $ne: true },
                    isLeaderboardBanned: { $ne: true },
                    isPromoter: { $ne: true },
                    isGuest: { $ne: true },
                    isAnonymous: { $ne: true }
                }).select('userId displayName photoUrl coins totalCoins countryCode isPromoter email').lean();

                const userMap = {};
                users.forEach(u => {
                    if (
                        u.userId &&
                        !excludedPromoterUserIds.has(String(u.userId).trim()) &&
                        !/^creator_/i.test(String(u.userId)) &&
                        !/@creator\.zodplaygames\.com$/i.test(String(u.email || ''))
                    ) {
                        userMap[String(u.userId).trim()] = u;
                    }
                });

                coinRewards.forEach(r => {
                    const earnedCoins = Number(r.totalCoins) || 0;
                    const u = userMap[String(r._id).trim()];
                    if (u && earnedCoins > 0 && !seenCoinsUserIds.has(u.userId) && topCoinsUsers.length < MAX_APP_LEADERBOARD_RANKS) {
                        seenCoinsUserIds.add(u.userId);
                        const userDisplayName = (u.displayName && u.displayName.trim().length > 0)
                            ? u.displayName.trim()
                            : 'Game Dost User';
                        topCoinsUsers.push({
                            userId: u.userId,
                            displayName: userDisplayName,
                            name: userDisplayName,
                            photoUrl: u.photoUrl || '',
                            coins: earnedCoins,
                            totalCoins: earnedCoins,
                            totalReferrals: 0,
                            countryCode: u.countryCode || 'IN'
                        });
                    }
                });
            }
        } catch (coinAggErr) {
            console.error('⚠️ Coin 24h aggregation warning:', coinAggErr);
        }

        // Sort topCoinsUsers descending by totalCoins
        topCoinsUsers.sort((a, b) => (b.totalCoins || 0) - (a.totalCoins || 0));

        // 2. Fetch Top Referrers in Current 24-Hour Cycle (Excluding Promoters & Non-User Attribution Keys)
        let topReferralUsers = [];

        try {
            const referralCounts = await User.aggregate([
                {
                    $match: {
                        createdAt: { $gte: cycleStartDate },
                        referredBy: {
                            $exists: true,
                            $type: 'string',
                            $ne: '',
                            $not: /^(creator_|https?:\/\/)/i,
                            ...(excludedRefKeyList.length > 0 ? { $nin: excludedRefKeyList } : {})
                        },
                        isGuest: { $ne: true },
                        isAnonymous: { $ne: true },
                        isBlocked: { $ne: true },
                        account_deleted: { $ne: true }
                    }
                },
                {
                    $group: {
                        _id: "$referredBy",
                        totalReferrals: { $sum: 1 }
                    }
                },
                {
                    $sort: { totalReferrals: -1 }
                },
                {
                    $limit: 150
                }
            ]);

            if (referralCounts && referralCounts.length > 0) {
                const referrerKeys = referralCounts.map(r => String(r._id).trim()).filter(Boolean);
                const referrers = await User.find({
                    $or: [
                        { userId: { $in: referrerKeys } },
                        { referralCode: { $in: referrerKeys } }
                    ],
                    isBlocked: { $ne: true },
                    account_deleted: { $ne: true },
                    isLeaderboardBanned: { $ne: true },
                    isPromoter: { $ne: true },
                    isGuest: { $ne: true },
                    isAnonymous: { $ne: true }
                })
                    .select('userId displayName photoUrl referralCode coins totalCoins countryCode isPromoter email')
                    .lean();

                const userLookup = {};
                referrers.forEach(u => {
                    if (
                        u.userId &&
                        !excludedPromoterUserIds.has(String(u.userId).trim()) &&
                        !/^creator_/i.test(String(u.userId)) &&
                        !/@creator\.zodplaygames\.com$/i.test(String(u.email || ''))
                    ) {
                        userLookup[String(u.userId).trim()] = u;
                        if (u.referralCode) userLookup[String(u.referralCode).trim()] = u;
                    }
                });

                // Merge referral counts when a user has referrals via both userId and referralCode
                const mergedReferralMap = new Map();
                referralCounts.forEach(r => {
                    const matchedUser = userLookup[String(r._id).trim()];
                    const countVal = Number(r.totalReferrals) || 0;
                    if (matchedUser && matchedUser.userId && countVal > 0) {
                        const existing = mergedReferralMap.get(matchedUser.userId);
                        if (existing) {
                            existing.totalReferrals += countVal;
                        } else {
                            const userDisplayName = (matchedUser.displayName && matchedUser.displayName.trim().length > 0)
                                ? matchedUser.displayName.trim()
                                : 'Game Dost User';
                            const userCoins = Number(matchedUser.totalCoins || matchedUser.coins || 0);
                            mergedReferralMap.set(matchedUser.userId, {
                                userId: matchedUser.userId,
                                displayName: userDisplayName,
                                name: userDisplayName,
                                photoUrl: matchedUser.photoUrl || '',
                                coins: userCoins,
                                totalCoins: userCoins,
                                totalReferrals: countVal,
                                countryCode: matchedUser.countryCode || 'IN'
                            });
                        }
                    }
                });

                topReferralUsers = Array.from(mergedReferralMap.values())
                    .filter(item => item.totalReferrals > 0)
                    .sort((a, b) => (b.totalReferrals || 0) - (a.totalReferrals || 0))
                    .slice(0, MAX_APP_LEADERBOARD_RANKS);
            }
        } catch (aggErr) {
            console.error('⚠️ Referral 24h aggregation warning:', aggErr);
        }

        const isReferralRequest = requestedType === 'referralBased';
        const activeLeaderboard = isReferralRequest ? topReferralUsers : topCoinsUsers;

        const responsePayload = {
            success: true,
            leaderboard: activeLeaderboard,
            coinsLeaderboard: topCoinsUsers,
            referralLeaderboard: topReferralUsers,
            cycleStartTime: cycleStartDate.getTime()
        };

        await cacheService.set(cacheKey, responsePayload, cacheService.getTtl('leaderboard'));
        return responsePayload;
            })().finally(() => {
                inflightLeaderboardBuilds.delete(cacheKey);
            });
            inflightLeaderboardBuilds.set(cacheKey, buildPromise);
        }

        const responsePayload = await buildPromise;
        const myStats = await computeMyStats(responsePayload);
        return res.json({ ...responsePayload, myStats });
    } catch (err) {
        console.error('❌ Get leaderboard error:', err);
        return res.status(500).json({ success: false, message: 'Failed to fetch leaderboard' });
    }
});

module.exports = router;
