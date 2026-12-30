const express = require('express');
const router = express.Router();
const connectMongo = require('../../admin/middlewares/connectMongo');
const verifyAuthToken = require('../../admin/middlewares/verifyAuthToken');
const verifyAppCheck = require('../../admin/middlewares/verifyAppCheck');
const antiReplayMiddleware = require('../../admin/middlewares/antiReplayMiddleware');
const { cryptoMiddleware } = require('../../admin/middlewares/cryptoMiddleware');
const { handlePayoutRoute } = require('../../admin/middlewares/handle-payout');
const WalletCatalog = require('../../admin/models/walletCatalog');
const PayoutRecord = require('../../admin/models/payoutRecord');
const User = require('../../admin/models/user');
const { DateTime } = require('luxon');
const AppData = require('../../admin/models/appData');
const UserDailyChallenge = require('../../admin/models/userDailyChallenge');
const RewardHistory = require('../../admin/models/rewardHistory');
const Giveaway = require('../../admin/models/giveaway');
const cacheService = require('../../services/cacheService');
let BattleMatch = null;
try {
    BattleMatch = require('../../battle-arena/models/battleMatch');
} catch (e) {
    // Battle arena optional
}

// Concurrency lock for payout requests to prevent race conditions & double-spend
const activePayoutRequests = new Set();

/**
 * Compute today's IST completion counts for a list of Redeem Check taskKeys
 */
async function computeRedeemTaskCounts(userId, user, taskKeys = [], opts = {}) {
    const nowIst = DateTime.now().setZone('Asia/Kolkata');
    const startOfDayIst = opts.startOfDayIst || nowIst.startOf('day').toJSDate();
    const todayIstDateStr = opts.todayIstDateStr || nowIst.toISODate();

    const uniqueKeys = [...new Set((Array.isArray(taskKeys) ? taskKeys : []).map(k => String(k || '').trim().toLowerCase()).filter(Boolean))];
    const counts = {};
    if (uniqueKeys.length === 0) {
        return { counts, dailyChallengeClaimed: false, todayIstDateStr };
    }

    const [userDailyChallenge, todayRewards] = await Promise.all([
        UserDailyChallenge.findOne({ userId, dateStr: todayIstDateStr }).lean(),
        RewardHistory.find({
            userId,
            $or: [
                { createdAt: { $gte: startOfDayIst } },
                { timestamp: { $gte: startOfDayIst } }
            ]
        }).lean()
    ]);

    let taskProgress = {};
    if (userDailyChallenge && userDailyChallenge.taskProgress) {
        if (typeof userDailyChallenge.taskProgress.get === 'function') {
            taskProgress = Object.fromEntries(userDailyChallenge.taskProgress);
        } else if (typeof userDailyChallenge.taskProgress === 'object') {
            taskProgress = userDailyChallenge.taskProgress;
        }
    }

    const dailyChallengeClaimed = Boolean(userDailyChallenge && userDailyChallenge.claimedReward === true);

    for (const taskKey of uniqueKeys) {
        let currentCount = 0;

        if (taskKey === 'super_offer') {
            const udcCount = Number(taskProgress['super_offer']) || 0;
            const userClaimsToday = (user && user.superOfferClaimsDateStr === todayIstDateStr) ? (Number(user.superOfferClaimsToday) || 0) : 0;
            let completedHistoryCount = 0;
            try {
                const SuperOfferHistory = require('../../admin/models/superOfferHistory');
                if (SuperOfferHistory) {
                    completedHistoryCount = await SuperOfferHistory.countDocuments({
                        userId,
                        stepNumber: 1,
                        status: 'completed',
                        $or: [
                            { completedAt: { $gte: startOfDayIst } },
                            { updatedAt: { $gte: startOfDayIst } }
                        ]
                    });
                }
            } catch (_) { }
            const rewardCount = todayRewards.filter(r => {
                const prov = String(r.provider || '').toLowerCase().trim();
                return prov === 'super offer completed' || (prov === 'super offer task' && Number(r.coins) > 0);
            }).length;
            currentCount = Math.max(udcCount, userClaimsToday, completedHistoryCount, rewardCount);
        } else if (taskKey === 'daily_challenge' || taskKey === 'daily_task') {
            const completedTasksCount = (userDailyChallenge && Array.isArray(userDailyChallenge.completedTasks)) ? userDailyChallenge.completedTasks.length : 0;
            const udcCount = Math.max(Number(taskProgress['daily_task']) || 0, Number(taskProgress['daily_challenge']) || 0);
            const rewardCount = todayRewards.filter(r => r.provider && /daily challenge|daily task/i.test(r.provider)).length;
            currentCount = Math.max(completedTasksCount, udcCount, rewardCount);
        } else if (taskKey === 'battle_arena') {
            const udcCount = Number(taskProgress['battle_arena']) || 0;
            const userBattlesToday = (user && user.battleInstallTaskAssignedDateStr === todayIstDateStr)
                ? Math.max(Number(user.freeBattlesJoinedToday) || 0, Number(user.battlesJoinedToday) || 0)
                : 0;
            let matchCount = 0;
            if (BattleMatch) {
                matchCount = await BattleMatch.countDocuments({
                    $or: [
                        { 'player1.userId': userId },
                        { 'player2.userId': userId },
                        { 'players.userId': userId }
                    ],
                    status: 'COMPLETED',
                    createdAt: { $gte: startOfDayIst }
                }).catch(() => 0);
            }
            const rewardCount = todayRewards.filter(r => r.provider && /battle/i.test(r.provider) && !/refund/i.test(r.provider)).length;
            currentCount = Math.max(udcCount, userBattlesToday, matchCount, rewardCount);
        } else if (taskKey === 'read_and_earn' || taskKey === 'read_earn') {
            const udcCount = Math.max(Number(taskProgress['read_and_earn']) || 0, Number(taskProgress['read_earn']) || 0);
            const rewardCount = todayRewards.filter(r => r.provider && /read/i.test(r.provider)).length;
            currentCount = Math.max(udcCount, rewardCount);
        } else if (taskKey === 'watch_earn' || taskKey === 'watch_video') {
            const udcCount = Math.max(Number(taskProgress['watch_earn']) || 0, Number(taskProgress['watch_video']) || 0);
            const rewardCount = todayRewards.filter(r => r.provider && /watch/i.test(r.provider)).length;
            currentCount = Math.max(udcCount, rewardCount);
        } else if (taskKey === 'play_games') {
            const udcCount = Number(taskProgress['play_games']) || 0;
            const rewardCount = todayRewards.filter(r => r.provider && /play games/i.test(r.provider)).length;
            currentCount = Math.max(udcCount, rewardCount);
        } else if (taskKey === 'arrow_wave' || taskKey === 'diamond_catch') {
            const udcCount = Math.max(Number(taskProgress['arrow_wave']) || 0, Number(taskProgress['diamond_catch']) || 0);
            const userGameClaimsToday = (user && user.gameAssignedDateStr === todayIstDateStr) ? (Number(user.gameClaimsToday) || 0) : 0;
            const rewardCount = todayRewards.filter(r => r.provider && /game gems|app install gems|catch|arrow wave/i.test(r.provider)).length;
            currentCount = Math.max(udcCount, userGameClaimsToday, rewardCount);
        } else if (taskKey === 'giveaway') {
            const udcCount = Number(taskProgress['giveaway']) || 0;
            let giveawayCount = 0;
            if (Giveaway) {
                giveawayCount = await Giveaway.countDocuments({
                    $or: [
                        { 'joinedHistory.userId': userId, 'joinedHistory.joinedAt': { $gte: startOfDayIst } },
                        { joinedUsers: userId, updatedAt: { $gte: startOfDayIst } }
                    ]
                }).catch(() => 0);
            }
            const rewardCount = todayRewards.filter(r => r.provider && /giveaway/i.test(r.provider)).length;
            currentCount = Math.max(udcCount, giveawayCount, rewardCount);
        } else if (taskKey === 'offerwall') {
            const udcCount = Number(taskProgress['offerwall']) || 0;
            const rewardCount = todayRewards.filter(r => r.provider && /pubscale|bitlabs|timewall|cpx|monlix|wannads|torox|lootably|adtowall|offerwall/i.test(r.provider)).length;
            currentCount = Math.max(udcCount, rewardCount);
        } else if (taskKey === 'survey') {
            const udcCount = Number(taskProgress['survey']) || 0;
            const rewardCount = todayRewards.filter(r => r.provider && /survey|bitlabs|cpx/i.test(r.provider)).length;
            currentCount = Math.max(udcCount, rewardCount);
        } else if (taskKey === 'daily_checkin') {
            const udcCount = Number(taskProgress['daily_checkin']) || 0;
            const userCheckinToday = (user && user.lastStreakDateStr === todayIstDateStr && user.streakClaimed === true) ? 1 : 0;
            const rewardCount = todayRewards.filter(r => r.provider && /daily check-in/i.test(r.provider)).length;
            currentCount = Math.max(udcCount, userCheckinToday, rewardCount);
        } else {
            const udcCount = Number(taskProgress[taskKey]) || 0;
            const regex = new RegExp(taskKey.replace(/_/g, '.*'), 'i');
            const rewardCount = todayRewards.filter(r => r.provider && regex.test(r.provider)).length;
            currentCount = Math.max(udcCount, rewardCount);
        }

        counts[taskKey] = currentCount;
    }

    return { counts, taskProgress, dailyChallengeClaimed, todayIstDateStr };
}

/**
 * Helper to validate Daily Max Payout and Redeem Check prerequisites
 */
async function validatePayoutEligibility(userId, user, appName) {
    try {
        if (!user || user.isGuest === true || user.isAnonymous === true) {
            return {
                eligible: false,
                message: 'Guest accounts cannot redeem coins. Please log in with Google to continue!'
            };
        }

        let appDataDoc = await AppData.findOne({ key: 'appData' }).lean();
        if (!appDataDoc && appName) {
            appDataDoc = await AppData.findOne({ appName }).lean();
        }
        const config = appDataDoc?.config || {};
        const dailyMaxPayout = Number(config.dailyMaxPayout !== undefined ? config.dailyMaxPayout : (appDataDoc?.dailyMaxPayout !== undefined ? appDataDoc.dailyMaxPayout : 0));
        const redeemCheck = config.redeemCheck || { enabled: false, rules: [] };

        // 1. Check Daily Max Payout
        const nowIst = DateTime.now().setZone('Asia/Kolkata');
        const startOfDayIst = nowIst.startOf('day').toJSDate();
        const todayIstDateStr = nowIst.toISODate(); // 'YYYY-MM-DD'

        if (dailyMaxPayout === 0) {
            return {
                eligible: false,
                message: 'Daily payout limit reached. Payouts are not allowed today.'
            };
        } else if (dailyMaxPayout > 0) {
            // Auto-reset user's daily withdraw counter when a new IST date starts
            let effectiveTodayCount = 0;
            if (user.dailyWithdrawDateStr === todayIstDateStr) {
                effectiveTodayCount = Number(user.dailyWithdrawCount) || 0;
            } else {
                const todayPayoutsCount = await PayoutRecord.countDocuments({
                    userId,
                    status: {
                        $in: [
                            'pending', 'inprogress', 'processing',
                            'success', 'completed', 'processed',
                            'PENDING', 'INPROGRESS', 'PROCESSING',
                            'SUCCESS', 'COMPLETED', 'PROCESSED'
                        ]
                    },
                    $or: [
                        { createdAt: { $gte: startOfDayIst } },
                        { timestamp: { $gte: startOfDayIst } }
                    ]
                });
                effectiveTodayCount = todayPayoutsCount;
                await User.updateOne(
                    { userId },
                    { $set: { dailyWithdrawCount: effectiveTodayCount, dailyWithdrawDateStr: todayIstDateStr } }
                ).catch(() => { });
            }

            if (effectiveTodayCount >= dailyMaxPayout) {
                return {
                    eligible: false,
                    message: `Daily payout limit of ${dailyMaxPayout} reached. Please try again tomorrow.`
                };
            }
        }

        // 2. Check Redeem Check (Task Prerequisites)
        if (redeemCheck && (redeemCheck.enabled === true || redeemCheck.enabled === 'true') && Array.isArray(redeemCheck.rules)) {
            const enabledRules = redeemCheck.rules.filter(r => r && (r.enabled === true || r.enabled === 'true'));
            if (enabledRules.length > 0) {
                const { counts, dailyChallengeClaimed } = await computeRedeemTaskCounts(
                    userId,
                    user,
                    enabledRules.map(r => r.taskKey),
                    { todayIstDateStr, startOfDayIst }
                );

                for (const rule of enabledRules) {
                    const taskKey = String(rule.taskKey || '').trim().toLowerCase();
                    const minCount = Math.max(1, Number(rule.minCount) || 1);
                    const defaultMsg = `Please complete ${rule.taskName || taskKey} before redeeming`;
                    const baseErrMsg = rule.errorMessage && rule.errorMessage.trim() ? rule.errorMessage.trim() : defaultMsg;

                    let currentCount = counts[taskKey] || 0;
                    if ((taskKey === 'daily_challenge' || taskKey === 'daily_task') && dailyChallengeClaimed) {
                        currentCount = Math.max(currentCount, minCount);
                    }

                    if (currentCount < minCount) {
                        const remainingCount = Math.max(0, minCount - currentCount);
                        let finalMsg = baseErrMsg;
                        if (finalMsg.includes('{completed}') || finalMsg.includes('{remaining}') || finalMsg.includes('{minCount}')) {
                            finalMsg = finalMsg
                                .replace(/\{completed\}/g, currentCount)
                                .replace(/\{remaining\}/g, remainingCount)
                                .replace(/\{minCount\}/g, minCount);
                        } else {
                            const cleanMsg = baseErrMsg.replace(/\.+$/, '').trim();
                            finalMsg = `${cleanMsg} (${remainingCount} remaining)`;
                        }

                        return {
                            eligible: false,
                            isRedeemCheck: true,
                            taskKey,
                            taskName: rule.taskName || taskKey,
                            currentCount,
                            minCount,
                            remainingCount,
                            message: finalMsg
                        };
                    }
                }
            }
        }

        return { eligible: true };
    } catch (err) {
        console.error('🔥 Error validating payout eligibility:', err);
        return { eligible: true };
    }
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

const COUNTRY_NAME_TO_CODE = {
    'GLOBAL': 'GLOBAL', 'ALL': 'GLOBAL', '*': 'GLOBAL', 'WORLDWIDE': 'GLOBAL',
    'INDIA': 'IN', 'IND': 'IN',
    'UNITED STATES': 'US', 'UNITED STATES OF AMERICA': 'US', 'USA': 'US',
    'UNITED KINGDOM': 'GB', 'UK': 'GB', 'GREAT BRITAIN': 'GB', 'GBR': 'GB',
    'PAKISTAN': 'PK', 'PAK': 'PK',
    'BANGLADESH': 'BD', 'BGD': 'BD',
    'NEPAL': 'NP', 'NPL': 'NP',
    'SRI LANKA': 'LK', 'LKA': 'LK',
    'CANADA': 'CA', 'CAN': 'CA',
    'AUSTRALIA': 'AU', 'AUS': 'AU',
    'UNITED ARAB EMIRATES': 'AE', 'UAE': 'AE', 'ARE': 'AE',
    'SAUDI ARABIA': 'SA', 'SAU': 'SA',
    'SOUTH AFRICA': 'ZA', 'ZAF': 'ZA',
    'MALAYSIA': 'MY', 'MYS': 'MY',
    'SINGAPORE': 'SG', 'SGP': 'SG',
    'INDONESIA': 'ID', 'IDN': 'ID',
    'PHILIPPINES': 'PH', 'PHL': 'PH',
    'VIETNAM': 'VN', 'VNM': 'VN',
    'THAILAND': 'TH', 'THA': 'TH',
    'GERMANY': 'DE', 'DEU': 'DE',
    'FRANCE': 'FR', 'FRA': 'FR',
    'BRAZIL': 'BR', 'BRA': 'BR',
    'MEXICO': 'MX', 'MEX': 'MX',
    'RUSSIA': 'RU', 'RUS': 'RU',
    'TURKEY': 'TR', 'TUR': 'TR',
    'EGYPT': 'EG', 'EGY': 'EG',
    'NIGERIA': 'NG', 'NGA': 'NG',
    'GHANA': 'GH', 'KENYA': 'KE', 'AFGHANISTAN': 'AF', 'ALGERIA': 'DZ',
    'ARGENTINA': 'AR', 'BELGIUM': 'BE', 'CHINA': 'CN', 'COLOMBIA': 'CO',
    'DENMARK': 'DK', 'IRAQ': 'IQ', 'IRELAND': 'IE', 'ISRAEL': 'IL',
    'ITALY': 'IT', 'JAPAN': 'JP', 'NEW ZEALAND': 'NZ', 'NETHERLANDS': 'NL',
    'NORWAY': 'NO', 'POLAND': 'PL', 'PORTUGAL': 'PT', 'SWEDEN': 'SE',
    'SWITZERLAND': 'CH', 'UKRAINE': 'UA', 'SPAIN': 'ES', 'QATAR': 'QA',
    'OMAN': 'OM', 'KUWAIT': 'KW', 'BAHRAIN': 'BH', 'SOUTH KOREA': 'KR',
    'KOREA': 'KR', 'HONG KONG': 'HK', 'TAIWAN': 'TW', 'AUSTRIA': 'AT',
    'FINLAND': 'FI', 'GREECE': 'GR', 'HUNGARY': 'HU', 'ROMANIA': 'RO',
    'MOROCCO': 'MA'
};

function normalizeCountryCode(raw) {
    const cleaned = String(raw || '').trim().toUpperCase();
    if (!cleaned || cleaned === 'UNKNOWN' || cleaned === 'NULL' || cleaned === 'UNDEFINED' || cleaned === 'N/A' || cleaned === 'NONE') {
        return '';
    }
    if (COUNTRY_NAME_TO_CODE[cleaned]) {
        return COUNTRY_NAME_TO_CODE[cleaned];
    }
    const parenMatch = cleaned.match(/\(([A-Z]{2})\)\s*$/);
    if (parenMatch) return parenMatch[1];
    return cleaned;
}

// Get Wallet Methods Catalog
router.all(['/wallet-methods', '/get-wallet-methods'], cryptoMiddleware, clientAuthMiddleware, async (req, res) => {
    try {
        await connectMongo();
        const appName = String(req.query.appName || req.body?.appName || '').trim();
        let countryResident = normalizeCountryCode(req.query.countryResident || req.body?.countryResident) || 'IN';
        const methodId = String(req.query.methodId || req.query.id || req.body?.methodId || req.body?.id || '').trim();

        const cacheKey = `wallet:methods:${appName || 'all'}:${countryResident}:${methodId || 'all'}`;
        const cached = await cacheService.get(cacheKey);
        if (cached) {
            return res.json(cached);
        }

        const baseQuery = {
            enabled: { $ne: false }
        };
        if (methodId) {
            baseQuery.methodId = methodId;
        }

        const mongoQuery = { ...baseQuery };
        if (appName) {
            mongoQuery.appName = { $regex: new RegExp(`^${appName.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}$`, 'i') };
        }

        let rawMethods = await WalletCatalog.find(mongoQuery).lean();
        if (appName && rawMethods.length === 0) {
            rawMethods = await WalletCatalog.find(baseQuery).lean();
        }
        const walletMethods = [];
        const configuredCountriesSet = new Set();

        for (const method of rawMethods) {
            // Check country match if restricted
            const allowedCountries = Array.isArray(method.country)
                ? method.country.map(c => normalizeCountryCode(c)).filter(Boolean)
                : [];
            for (const c of allowedCountries) {
                if (c && c !== 'GLOBAL') configuredCountriesSet.add(c);
            }

            const isGlobalMethod = allowedCountries.length === 0 || allowedCountries.includes('GLOBAL');
            if (!isGlobalMethod && countryResident !== 'GLOBAL' && !allowedCountries.includes(countryResident)) {
                continue;
            }
            if (!isGlobalMethod && countryResident === 'GLOBAL') {
                continue;
            }

            // Exclude countries filter
            const exCountries = Array.isArray(method.ex_country)
                ? method.ex_country.map(c => normalizeCountryCode(c)).filter(Boolean)
                : [];
            if (countryResident !== 'GLOBAL' && exCountries.includes(countryResident)) {
                continue;
            }

            // Filter enabled denominations & sort by amount
            const enabledDenoms = Array.isArray(method.denominations)
                ? method.denominations
                    .filter(d => d.enabled !== false)
                    .map(d => ({
                        id: d.denomId,
                        amount: Number(d.amount) || 0,
                        coins: Number(d.coins) || 0,
                        enabled: true,
                        subtitle: d.subtitle || ''
                    }))
                    .sort((a, b) => a.amount - b.amount)
                : [];

            walletMethods.push({
                id: method.methodId,
                title: method.title || method.methodId,
                enabled: true,
                autoPayment: !!method.autoPayment,
                image: method.image || '',
                rank: Number(method.rank) || 0,
                symbol: method.symbol || '₹',
                country: isGlobalMethod ? ['GLOBAL'] : allowedCountries,
                validators: Array.isArray(method.validators) ? method.validators : [],
                hints: method.hints || {},
                denominations: enabledDenoms
            });
        }

        // Sort by rank, then id
        walletMethods.sort((a, b) => a.rank - b.rank || a.id.localeCompare(b.id));

        let appDataDoc = await AppData.findOne({ key: 'appData' }).lean();
        const hideDenomConfig = appDataDoc?.config?.hideDenomination || { enabled: false };

        const responsePayload = {
            success: true,
            methods: walletMethods,
            hideDenomination: hideDenomConfig,
            selectedCountry: countryResident,
            availableCountries: Array.from(configuredCountriesSet)
        };
        await cacheService.set(cacheKey, responsePayload, cacheService.getTtl('global'));
        return res.json(responsePayload);
    } catch (err) {
        console.error('❌ Get wallet methods error:', err);
        return res.status(500).json({ success: false, message: 'Failed to fetch wallet methods' });
    }
});

// Get Payout History
router.all(['/history', '/payout-history'], verifyAuthToken, async (req, res) => {
    try {
        await connectMongo();
        const userId = req.userId || req.body?.userId;
        const history = await PayoutRecord.find({ userId }).sort({ timestamp: -1 }).lean();
        return res.json({ success: true, history });
    } catch (err) {
        console.error('❌ Get payout history error:', err);
        return res.status(500).json({ success: false, message: 'Failed to fetch payout history' });
    }
});

// Request Payout
router.post('/request', cryptoMiddleware, antiReplayMiddleware, verifyAuthToken, verifyAppCheck, async (req, res) => {
    let coinsDeductedFlag = false;
    let coinsToRefund = 0;
    let targetUserId = null;
    let lockKey = null;

    try {
        await connectMongo();
        const userId = req.userId;
        targetUserId = userId;
        let { coinsRequired, amount, paymentMethod, paymentDetail, id, symbol, image, appName } = req.body;

        if (!userId) {
            return res.status(400).json({ success: false, response: 'error', message: 'Missing user authentication' });
        }

        lockKey = `payout_lock:${userId}`;
        if (activePayoutRequests.has(lockKey)) {
            return res.status(429).json({
                success: false,
                response: 'error',
                message: 'A withdrawal request is already being processed. Please wait a moment.'
            });
        }
        activePayoutRequests.add(lockKey);

        const user = await User.findOne({ userId });
        if (!user) {
            return res.status(404).json({ success: false, response: 'error', message: 'User not found' });
        }

        if (user.isGuest || user.isAnonymous) {
            return res.status(403).json({
                success: false,
                response: 'error',
                message: 'Guest accounts cannot redeem coins. Please log in with Google to continue!'
            });
        }

        if (user.payoutBlocked) {
            return res.status(403).json({
                success: false,
                response: 'error',
                message: user.payoutBlockReason || 'Redemptions are currently blocked for your account.'
            });
        }

        appName = String(appName || user.appName || '').trim();

        // 🛡️ Verify Daily Max Payout limit and Redeem Check prerequisites
        const eligibility = await validatePayoutEligibility(userId, user, appName);
        if (!eligibility.eligible) {
            return res.status(400).json({
                success: false,
                response: 'error',
                isRedeemCheck: eligibility.isRedeemCheck === true,
                message: eligibility.message,
                taskKey: eligibility.taskKey,
                taskName: eligibility.taskName,
                currentCount: eligibility.currentCount,
                minCount: eligibility.minCount,
                remainingCount: eligibility.remainingCount
            });
        }
        let catalogItem = null;
        let selectedDenom = null;

        // 1. If denomination ID is passed, resolve from WalletCatalog
        if (id) {
            catalogItem = await WalletCatalog.findOne({
                'denominations.denomId': id,
                enabled: { $ne: false }
            }).lean();

            if (catalogItem) {
                selectedDenom = (catalogItem.denominations || []).find(d => d.denomId === id && d.enabled !== false);
            }
        }

        // 2. If not found by denomId, lookup catalog item by paymentMethod
        if (!catalogItem && paymentMethod) {
            const query = { methodId: paymentMethod, enabled: { $ne: false } };
            if (appName) {
                catalogItem = await WalletCatalog.findOne({
                    appName: { $regex: new RegExp(`^${appName.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}$`, 'i') },
                    ...query
                }).lean();
            }
            if (!catalogItem) {
                catalogItem = await WalletCatalog.findOne(query).lean();
            }
        }

        if (!catalogItem || catalogItem.enabled === false) {
            return res.status(400).json({ success: false, response: 'error', message: 'This payout method is currently disabled' });
        }

        // 3. If denomination was not matched by ID, match by exact amount and coins in the catalog
        if (!selectedDenom && Array.isArray(catalogItem.denominations)) {
            const reqAmount = Number(amount);
            const reqCoins = Number(coinsRequired);
            selectedDenom = catalogItem.denominations.find(d =>
                d.enabled !== false &&
                Number(d.amount) === reqAmount &&
                Number(d.coins) === reqCoins
            );
        }

        // 🛡️ STRICT SECURITY GUARD: If denomination is not valid in catalog, REJECT the request!
        if (!selectedDenom) {
            return res.status(400).json({
                success: false,
                response: 'error',
                message: 'Invalid withdrawal amount or denomination'
            });
        }

        // 🛡️ FORCE official values from verified database catalog (never trust client payload)
        paymentMethod = catalogItem.methodId;
        coinsRequired = Number(selectedDenom.coins) || 0;
        amount = Number(selectedDenom.amount) || 0;
        symbol = catalogItem.symbol || symbol || '₹';
        image = catalogItem.image || image || '';

        if (!coinsRequired || coinsRequired <= 0 || !paymentMethod) {
            return res.status(400).json({ success: false, response: 'error', message: 'Invalid payout details' });
        }

        // Extract payment detail if not provided in req.body
        if (!paymentDetail && user[paymentMethod]) {
            paymentDetail = user[paymentMethod];
        }

        // 🛡️ Reject empty payment details BEFORE deducting coins
        const hasValidPaymentDetail = (() => {
            if (paymentDetail === null || paymentDetail === undefined) return false;
            if (typeof paymentDetail === 'string') return paymentDetail.trim().length > 0;
            if (typeof paymentDetail === 'object') {
                return Object.values(paymentDetail).some(v => String(v ?? '').trim().length > 0);
            }
            return String(paymentDetail).trim().length > 0;
        })();

        if (!hasValidPaymentDetail) {
            return res.status(400).json({
                success: false,
                response: 'error',
                message: 'Payment details (email / UPI ID) are required to redeem.'
            });
        }

        const clientIp = req.headers['cf-connecting-ip'] ||
            req.headers['x-forwarded-for']?.split(',')[0] ||
            req.headers['x-real-ip'] ||
            req.ip ||
            req.socket?.remoteAddress ||
            '';
        const cleanIp = String(clientIp).trim().replace(/^::ffff:/, '');

        // 🛡️ ATOMIC MongoDB deduction: Prevents concurrent double-spend / multi-tap exploit
        const deductedUser = await User.findOneAndUpdate(
            {
                userId,
                coins: { $gte: coinsRequired },
                isBlocked: { $ne: true },
                blocked: { $ne: true },
                payoutBlocked: { $ne: true },
                isGuest: { $ne: true },
                isAnonymous: { $ne: true }
            },
            {
                $inc: { coins: -coinsRequired },
                $set: { lastActiveAt: new Date(), ...(cleanIp ? { ipAddress: cleanIp } : {}) }
            },
            { new: true }
        );

        if (!deductedUser) {
            return res.status(400).json({
                success: false,
                response: 'error',
                message: 'Insufficient coins balance or account restricted'
            });
        }
        coinsDeductedFlag = true;
        coinsToRefund = coinsRequired;

        const orderId = `DP_${Date.now()}_${Math.floor(1000 + Math.random() * 9000)}`;
        const globalAppDataDoc = await AppData.findOne({ key: 'appData' }).lean();
        const masterForcePendingWithdraw = globalAppDataDoc?.config?.masterForcePendingWithdraw === true;
        let isAutoPayment = !masterForcePendingWithdraw && catalogItem && catalogItem.autoPayment === true;

        // Global Instant Payout Threshold check (when ON & limit > 0, forces ALL new requests to pending after limit is reached)
        const globalInstantThreshold = globalAppDataDoc?.config?.instantThreshold;
        if (isAutoPayment && globalInstantThreshold && globalInstantThreshold.enabled === true) {
            const thresholdLimit = Number(globalInstantThreshold.limit) || 0;
            if (thresholdLimit > 0) {
                try {
                    const thresholdAgg = await PayoutRecord.aggregate([
                        {
                            $match: {
                                appName: appName,
                                status: { $in: ['success', 'completed', 'processed', 'SUCCESS', 'COMPLETED', 'PROCESSED'] }
                            }
                        },
                        {
                            $group: {
                                _id: null,
                                totalAmount: {
                                    $sum: {
                                        $convert: { input: '$amount', to: 'double', onError: 0, onNull: 0 }
                                    }
                                }
                            }
                        }
                    ]);
                    const totalSuccessAmount = Number(thresholdAgg[0]?.totalAmount) || 0;
                    if (totalSuccessAmount >= thresholdLimit) {
                        isAutoPayment = false;
                        console.log(`🛑 [GlobalInstantThreshold] Total ${totalSuccessAmount}/${thresholdLimit} reached — forcing order ${orderId} (${paymentMethod}) to pending`);
                    }
                } catch (threshErr) {
                    console.error('⚠️ Global instant threshold check failed:', threshErr.message);
                }
            }
        }

        // Premium Pay check (when ON, only users with >= minSuccessRedeems get Instant Auto; others go to pending)
        const premiumPayConfig = globalAppDataDoc?.config?.premiumPay;
        if (isAutoPayment && premiumPayConfig && premiumPayConfig.enabled === true) {
            const minSuccessRedeems = Math.max(1, parseInt(premiumPayConfig.minSuccessRedeems, 10) || 1);
            try {
                const userSuccessCount = await PayoutRecord.countDocuments({
                    userId,
                    status: { $in: ['success', 'completed', 'processed', 'SUCCESS', 'COMPLETED', 'PROCESSED'] }
                });
                if (userSuccessCount < minSuccessRedeems) {
                    isAutoPayment = false;
                    console.log(`👑 [PremiumPay] User ${userId} has ${userSuccessCount}/${minSuccessRedeems} success redeems — forcing order ${orderId} (${paymentMethod}) to pending`);
                }
            } catch (ppErr) {
                console.error('⚠️ Premium Pay check failed:', ppErr.message);
            }
        }
        const rawReqCountry = req.body?.country || req.body?.countryResident || (typeof paymentDetail === 'object' && paymentDetail !== null ? paymentDetail.country : '') || '';
        const resolvedCountry = normalizeCountryCode(rawReqCountry) || normalizeCountryCode(user.country) || 'IN';

        const payout = await PayoutRecord.create({
            orderId,
            userId,
            appName: appName,
            methodName: paymentMethod,
            coins: coinsRequired,
            amount: amount,
            symbol: symbol,
            image: image,
            country: resolvedCountry,
            status: isAutoPayment ? 'inprogress' : 'pending',
            autoPayment: isAutoPayment,
            methodDetails: typeof paymentDetail === 'object' ? paymentDetail : { email: paymentDetail || user.email, upiId: paymentDetail },
            email: user.email || (typeof paymentDetail === 'string' ? paymentDetail : paymentDetail?.email || ''),
            timestamp: new Date()
        });

        // 📅 Track per-user daily withdraw count (auto-resets on new IST date)
        try {
            const { DateTime } = require('luxon');
            const todayIst = DateTime.now().setZone('Asia/Kolkata').toISODate();
            if (user.dailyWithdrawDateStr === todayIst) {
                await User.updateOne({ userId }, { $inc: { dailyWithdrawCount: 1 } });
            } else {
                await User.updateOne({ userId }, { $set: { dailyWithdrawCount: 1, dailyWithdrawDateStr: todayIst } });
            }
        } catch (_) { }

        // 🌐 Outgoing Postback Trigger for First Withdraw/Redeem (Case 2)
        try {
            const previousPayouts = await PayoutRecord.countDocuments({ userId, orderId: { $ne: orderId }, status: { $in: ['success', 'completed', 'processed', 'SUCCESS', 'COMPLETED', 'PROCESSED'] } });
            if (previousPayouts === 0) {
                if (user.publisherRef && user.publisherUid) {
                    const triggerOutgoingPostback = require('../../services/publisherPostbackService');
                    triggerOutgoingPostback({
                        user,
                        offerId: 'first_withdraw',
                        coins: coinsRequired,
                        eventId: ''
                    }).catch(err => console.error("⚠️ S2S Outgoing Postback error:", err.message));
                }
            }
        } catch (postbackErr) {
            console.error("⚠️ Payout postback check failed:", postbackErr.message);
        }

        if (isAutoPayment) {
            const dummyRes = {
                status: (code) => ({ json: (d) => d }),
                json: (d) => d
            };
            try {
                const payoutDataForAuto = payout.toObject();
                payoutDataForAuto[paymentMethod] = payout.methodDetails;
                payoutDataForAuto.email = payout.email || user.email;

                await handlePayoutRoute(null, dummyRes, {
                    db: null,
                    dbState: { appName },
                    payoutRef: null,
                    payoutData: payoutDataForAuto,
                    orderId: payout.orderId,
                    FieldValue: null
                });

                const updatedPayout = await PayoutRecord.findOne({ orderId }).lean();
                if (updatedPayout) {
                    if (updatedPayout.status === 'failed') {
                        const freshUser = await User.findOne({ userId }).lean();
                        return res.json({
                            success: false,
                            response: 'error',
                            message: updatedPayout.message || 'Payout failed at provider gateway. Coins have been refunded.',
                            coins: freshUser ? freshUser.coins : user.coins + coinsRequired,
                            payout: updatedPayout
                        });
                    }

                    return res.json({
                        success: true,
                        response: 'success',
                        message: updatedPayout.status === 'success' ? 'Payout completed successfully' : 'Payout request submitted',
                        coins: user.coins,
                        payout: updatedPayout
                    });
                }
            } catch (autoErr) {
                console.error('🔥 Auto-payout execution error:', autoErr);
            }
        }

        // Send Push Notification
        try {
            const sendNotificationViaApi = require('../../admin/middlewares/send-notification-api');
            sendNotificationViaApi({
                title: 'Withdrawal Request Submitted! ⏳',
                body: `Your withdrawal request of ₹${amount} has been received and is under review.`,
                userId: userId,
            }).catch(e => console.warn('⚠️ Payout request push error:', e?.message || e));
        } catch (_) { }

        return res.json({
            success: true,
            response: 'success',
            message: 'Payout request submitted successfully',
            coins: deductedUser.coins,
            payout
        });
    } catch (err) {
        console.error('❌ Payout request error:', err);
        if (coinsDeductedFlag && targetUserId && coinsToRefund > 0) {
            await User.updateOne(
                { userId: targetUserId },
                { $inc: { coins: coinsToRefund } }
            ).catch(e => console.error('Failed to refund coins on error:', e));
        }
        return res.status(500).json({ success: false, response: 'error', message: err?.message || 'Failed to request payout' });
    } finally {
        if (lockKey) {
            activePayoutRequests.delete(lockKey);
        }
    }
});

router.computeRedeemTaskCounts = computeRedeemTaskCounts;

module.exports = router;
