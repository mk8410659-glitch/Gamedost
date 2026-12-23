const express = require('express');
const router = express.Router();
const connectMongo = require('../admin/middlewares/connectMongo');
const DeveloperApiKey = require('../admin/models/developerApiKey');

const crypto = require('crypto');
const User = require('../admin/models/user');
const PayoutRecord = require('../admin/models/payoutRecord');
const RewardHistory = require('../admin/models/rewardHistory');
const PostbackLogs = require('../admin/models/postbackLogs');
const ScreenshotProof = require('../admin/models/screenshotProof');
const BattleMatch = require('../battle-arena/models/battleMatch');
const DailyTask = require('../admin/models/dailyTask');
const ReadEarn = require('../admin/models/readEarn');
const Giveaway = require('../admin/models/giveaway');
const PromoCode = require('../admin/models/promoCode');
const AppData = require('../admin/models/appData');
const WalletCatalog = require('../admin/models/walletCatalog');
const cacheService = require('../services/cacheService');
const rateLimiter = require('../admin/middlewares/rateLimiter');

// Helpers for IP extraction, CIDR whitelist matching & input sanitization
function normalizeIp(raw) {
    let ip = String(raw || '').trim();
    if (ip.startsWith('::ffff:')) {
        ip = ip.substring(7);
    }
    if (ip === '::1') {
        ip = '127.0.0.1';
    }
    return ip;
}

function getClientIp(req) {
    const realIp = req.headers['x-real-ip'];
    if (realIp) {
        return normalizeIp(realIp);
    }
    const forwarded = req.headers['x-forwarded-for'];
    if (forwarded) {
        const parts = String(forwarded).split(',').map(s => s.trim()).filter(Boolean);
        if (parts.length > 0) {
            return normalizeIp(parts[parts.length - 1]);
        }
    }
    return normalizeIp(req.socket?.remoteAddress || req.ip || '');
}

function ipMatchesRule(clientIp, rule) {
    const cleanRule = normalizeIp(rule);
    if (!cleanRule) return false;
    if (cleanRule === '*' || cleanRule === clientIp) return true;

    const cidrMatch = cleanRule.match(/^(\d+\.\d+\.\d+\.\d+)\/(\d+)$/);
    const ipMatch = clientIp.match(/^(\d+)\.(\d+)\.(\d+)\.(\d+)$/);
    if (cidrMatch && ipMatch) {
        const prefix = Number(cidrMatch[2]);
        if (!Number.isInteger(prefix) || prefix < 0 || prefix > 32) return false;
        const ruleOctets = cidrMatch[1].split('.');
        if (ruleOctets.some(o => Number(o) > 255)) return false;
        const toInt = (octets) => octets.reduce((acc, o) => ((acc << 8) + (Number(o) & 255)) >>> 0, 0);
        const mask = prefix === 0 ? 0 : (0xffffffff << (32 - prefix)) >>> 0;
        return (toInt(ipMatch.slice(1)) & mask) === (toInt(ruleOctets) & mask);
    }
    return false;
}

function escapeRegex(val) {
    return String(val || '').replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
}

function sanitizeString(str) {
    if (typeof str !== 'string') return '';
    return str.replace(/<[^>]*>?/gm, '').trim();
}

// Enable CORS for external integration clients calling /api/integrations/*
router.use((req, res, next) => {
    if ((req.originalUrl || '').toLowerCase().startsWith('/api/integrations')) {
        res.setHeader('Access-Control-Allow-Origin', '*');
        res.setHeader('Access-Control-Allow-Methods', 'GET, POST, PUT, PATCH, DELETE, OPTIONS');
        res.setHeader('Access-Control-Allow-Headers', 'Content-Type, Authorization, x-api-key');
        if (req.method === 'OPTIONS') {
            return res.status(204).end();
        }
    }
    next();
});

// 120 requests/minute rate limiter per API key / client IP
const integrationRateLimiter = rateLimiter({
    windowMs: 60 * 1000,
    max: 120,
    keyPrefix: 'rl:integration',
    keyGenerator: (req) => {
        const apiKey = req.headers['x-api-key'] || req.query.api_key || req.headers['authorization']?.replace(/^Bearer\s+/i, '');
        return apiKey || getClientIp(req);
    }
});

// Security key check middleware
function validateApiKey(requiredScope) {
    return async (req, res, next) => {
        try {
            const apiKey = req.headers['x-api-key'] || req.query.api_key || req.headers['authorization']?.replace(/^Bearer\s+/i, '');
            if (!apiKey) {
                return res.status(401).json({
                    success: false,
                    message: 'API Key is missing. Pass it in x-api-key header, Authorization header, or api_key query parameter.'
                });
            }

            await connectMongo();
            const keyDoc = await DeveloperApiKey.findOne({ apiKey, isActive: true });
            if (!keyDoc) {
                return res.status(401).json({ success: false, message: 'Invalid, inactive or revoked API Key.' });
            }

            // Client IP Whitelist Check (if configured)
            const clientIp = getClientIp(req);
            if (Array.isArray(keyDoc.allowedIps) && keyDoc.allowedIps.length > 0) {
                const configuredIps = keyDoc.allowedIps.map(ip => String(ip).trim()).filter(Boolean);
                const isIpAllowed = configuredIps.some(rule => ipMatchesRule(clientIp, rule));
                if (configuredIps.length > 0 && !isIpAllowed) {
                    return res.status(403).json({
                        success: false,
                        message: `Access denied. Client IP (${clientIp}) is not authorized for this API Key.`
                    });
                }
            }

            const scopes = Array.isArray(keyDoc.scopes) ? keyDoc.scopes : [];
            const isAuthorized = scopes.includes(requiredScope) ||
                scopes.includes('*') ||
                (requiredScope === 'referral_codes_manage' && scopes.includes('user_data')) ||
                (requiredScope.startsWith('tasks_') && (scopes.includes('tasks_manage') || scopes.includes('*'))) ||
                (requiredScope.startsWith('coins_') && (scopes.includes('coins_manage') || scopes.includes('*')));

            if (!isAuthorized) {
                return res.status(403).json({
                    success: false,
                    message: `Access denied. Active API key does not have the '${requiredScope}' permission scope.`
                });
            }

            // Audit tracking update (asynchronous)
            DeveloperApiKey.updateOne(
                { _id: keyDoc._id },
                {
                    $inc: { usageCount: 1 },
                    $set: { lastUsedAt: new Date(), lastUsedIp: clientIp }
                }
            ).catch(auditErr => console.error('DeveloperApiKey audit tracking warning:', auditErr.message));

            req.apiKeyDoc = keyDoc;
            req.clientIp = clientIp;
            next();
        } catch (err) {
            console.error('❌ Integration API Auth Error:', err);
            return res.status(500).json({ success: false, message: 'Internal Server Error' });
        }
    };
}

// 1. App Overview & Analytics aggregates
router.get('/app-analytics', async (req, res, next) => {
    const middleware = await validateApiKey('app_analytics');
    return middleware(req, res, next);
}, async (req, res) => {
    try {
        const totalUsers = await User.countDocuments();

        const startOfToday = new Date();
        startOfToday.setHours(0, 0, 0, 0);
        const activeToday = await User.countDocuments({ lastActiveAt: { $gte: startOfToday } });
        const usersToday = await User.countDocuments({ firstLogin: { $gte: startOfToday } });

        const balanceAggregation = await User.aggregate([
            { $group: { _id: null, totalCoins: { $sum: "$coins" }, totalGems: { $sum: "$gems" } } }
        ]);
        const coinsCirculation = balanceAggregation[0]?.totalCoins || 0;
        const gemsCirculation = balanceAggregation[0]?.totalGems || 0;

        const totalPayoutsCount = await PayoutRecord.countDocuments();
        const pendingPayoutsCount = await PayoutRecord.countDocuments({ status: 'pending' });

        const payoutsAggregation = await PayoutRecord.aggregate([
            { $group: { _id: "$status", count: { $sum: 1 }, totalAmount: { $sum: "$amount" } } }
        ]);

        return res.json({
            success: true,
            timestamp: new Date(),
            summary: {
                totalUsers,
                usersRegisteredToday: usersToday,
                activeUsersToday: activeToday,
                coinsInCirculation: coinsCirculation,
                gemsInCirculation: gemsCirculation,
                payoutsTotalCount: totalPayoutsCount,
                payoutsPendingCount: pendingPayoutsCount,
                payoutsSummaryList: payoutsAggregation.map(item => ({
                    status: item._id,
                    count: item.count,
                    totalValue: item.totalAmount
                }))
            }
        });
    } catch (err) {
        console.error('❌ app-analytics API error:', err);
        return res.status(500).json({ success: false, message: 'Internal Server Error' });
    }
});

// 2. User Accounts Profiles
router.get('/user-data', async (req, res, next) => {
    const middleware = await validateApiKey('user_data');
    return middleware(req, res, next);
}, async (req, res) => {
    try {
        const limit = Math.min(parseInt(req.query.limit) || 50, 200);
        const page = Math.max(parseInt(req.query.page) || 1, 1);
        const skip = (page - 1) * limit;

        const query = {};
        if (req.query.userId) query.userId = req.query.userId;
        if (req.query.gaid) query.gaid = req.query.gaid;
        if (req.query.isBlocked) query.isBlocked = req.query.isBlocked === 'true';

        const usersList = await User.find(query)
            .select('userId displayName email coins gems isBlocked isGuest firstLogin lastActiveAt physicalDeviceId source publisherRef publisherUid gaid')
            .skip(skip)
            .limit(limit)
            .sort({ firstLogin: -1 })
            .lean();

        const totalCount = await User.countDocuments(query);

        return res.json({
            success: true,
            page,
            limit,
            total: totalCount,
            data: usersList
        });
    } catch (err) {
        console.error('❌ user-data API error:', err);
        return res.status(500).json({ success: false, message: 'Internal Server Error' });
    }
});

// 3. Redemptions/Payouts history logs
router.get('/payout-history', async (req, res, next) => {
    const middleware = await validateApiKey('payout_history');
    return middleware(req, res, next);
}, async (req, res) => {
    try {
        const limit = Math.min(parseInt(req.query.limit) || 50, 200);
        const page = Math.max(parseInt(req.query.page) || 1, 1);
        const skip = (page - 1) * limit;

        const query = {};
        if (req.query.userId) query.userId = req.query.userId;
        if (req.query.status) query.status = req.query.status;

        const payoutsList = await PayoutRecord.find(query)
            .skip(skip)
            .limit(limit)
            .sort({ timestamp: -1 })
            .lean();

        const totalCount = await PayoutRecord.countDocuments(query);

        return res.json({
            success: true,
            page,
            limit,
            total: totalCount,
            data: payoutsList
        });
    } catch (err) {
        console.error('❌ payout-history API error:', err);
        return res.status(500).json({ success: false, message: 'Internal Server Error' });
    }
});

// 4. Reward history coin logs
router.get('/reward-history', async (req, res, next) => {
    const middleware = await validateApiKey('reward_history');
    return middleware(req, res, next);
}, async (req, res) => {
    try {
        const limit = Math.min(parseInt(req.query.limit) || 50, 200);
        const page = Math.max(parseInt(req.query.page) || 1, 1);
        const skip = (page - 1) * limit;

        const query = {};
        if (req.query.userId) query.userId = req.query.userId;
        if (req.query.provider) query.provider = req.query.provider;

        const rewardsList = await RewardHistory.find(query)
            .skip(skip)
            .limit(limit)
            .sort({ timestamp: -1 })
            .lean();

        const totalCount = await RewardHistory.countDocuments(query);

        return res.json({
            success: true,
            page,
            limit,
            total: totalCount,
            data: rewardsList
        });
    } catch (err) {
        console.error('❌ reward-history API error:', err);
        return res.status(500).json({ success: false, message: 'Internal Server Error' });
    }
});

// 5. Offerwall postback completion logs
router.get('/offerwall-history', async (req, res, next) => {
    const middleware = await validateApiKey('offerwall_history');
    return middleware(req, res, next);
}, async (req, res) => {
    try {
        const limit = Math.min(parseInt(req.query.limit) || 50, 200);
        const page = Math.max(parseInt(req.query.page) || 1, 1);
        const skip = (page - 1) * limit;

        const query = {};
        if (req.query.userId) query.userId = req.query.userId;
        if (req.query.offerId) query.offerId = req.query.offerId;

        const postbackLogsList = await PostbackLogs.find(query)
            .skip(skip)
            .limit(limit)
            .sort({ completedAt: -1 })
            .lean();

        const totalCount = await PostbackLogs.countDocuments(query);

        return res.json({
            success: true,
            page,
            limit,
            total: totalCount,
            data: postbackLogsList
        });
    } catch (err) {
        console.error('❌ offerwall-history API error:', err);
        return res.status(500).json({ success: false, message: 'Internal Server Error' });
    }
});

// 6. Super Offer screenshot proofs history
router.get('/super-offer-history', async (req, res, next) => {
    const middleware = await validateApiKey('super_offer_history');
    return middleware(req, res, next);
}, async (req, res) => {
    try {
        const limit = Math.min(parseInt(req.query.limit) || 50, 200);
        const page = Math.max(parseInt(req.query.page) || 1, 1);
        const skip = (page - 1) * limit;

        const query = {};
        if (req.query.userId) query.userId = req.query.userId;
        if (req.query.status) query.status = req.query.status;

        const proofs = await ScreenshotProof.find(query)
            .skip(skip)
            .limit(limit)
            .sort({ createdAt: -1 })
            .lean();

        const totalCount = await ScreenshotProof.countDocuments(query);

        return res.json({
            success: true,
            page,
            limit,
            total: totalCount,
            data: proofs
        });
    } catch (err) {
        console.error('❌ super-offer-history API error:', err);
        return res.status(500).json({ success: false, message: 'Internal Server Error' });
    }
});

// 7. Battle Arena matches & leaderboard statistics
router.get('/battle-arena-stats', async (req, res, next) => {
    const middleware = await validateApiKey('battle_arena_stats');
    return middleware(req, res, next);
}, async (req, res) => {
    try {
        const limit = Math.min(parseInt(req.query.limit) || 50, 200);
        const page = Math.max(parseInt(req.query.page) || 1, 1);
        const skip = (page - 1) * limit;

        const query = {};
        if (req.query.status) query.status = req.query.status;

        const matches = await BattleMatch.find(query)
            .skip(skip)
            .limit(limit)
            .sort({ createdAt: -1 })
            .lean();

        const totalCount = await BattleMatch.countDocuments(query);

        return res.json({
            success: true,
            page,
            limit,
            total: totalCount,
            data: matches
        });
    } catch (err) {
        console.error('❌ battle-arena-stats API error:', err);
        return res.status(500).json({ success: false, message: 'Internal Server Error' });
    }
});

// =========================================================================
// 8. TASKS CRUD API (Fetch, Create, Edit, Delete)
// =========================================================================

// 8.1 Fetch Tasks (GET /api/integrations/tasks or /api/tasks)
router.get('/tasks', validateApiKey('tasks_read'), async (req, res) => {
    try {
        const page = Math.max(parseInt(req.query.page) || 1, 1);
        const limit = Math.min(Math.max(parseInt(req.query.limit) || 20, 1), 100);
        const skip = (page - 1) * limit;

        const query = {};
        if (req.query.offerType) {
            query.offerType = req.query.offerType;
        }
        if (req.query.offerCategory) {
            query.offerCategory = req.query.offerCategory;
        }
        if (req.query.provider) {
            query.provider = req.query.provider;
        }
        if (req.query.country) {
            query.countries = { $in: [req.query.country.toUpperCase(), 'ALL'] };
        }
        if (req.query.search || req.query.q) {
            const term = String(req.query.search || req.query.q).trim();
            query.$or = [
                { offerName: { $regex: term, $options: 'i' } },
                { offerId: { $regex: term, $options: 'i' } },
                { provider: { $regex: term, $options: 'i' } }
            ];
        }

        const [tasks, total] = await Promise.all([
            DailyTask.find(query).skip(skip).limit(limit).sort({ createdAt: -1 }).lean(),
            DailyTask.countDocuments(query)
        ]);

        return res.json({
            success: true,
            page,
            limit,
            total,
            totalPages: Math.ceil(total / limit),
            data: tasks
        });
    } catch (err) {
        console.error('❌ Error fetching tasks via API:', err);
        return res.status(500).json({ success: false, message: err.message || 'Internal Server Error' });
    }
});

// 8.2 Get Single Task Details (GET /api/integrations/tasks/:id)
router.get('/tasks/:id', validateApiKey('tasks_read'), async (req, res) => {
    try {
        const id = req.params.id;
        const task = await DailyTask.findOne({
            $or: [
                { _id: id.match(/^[0-9a-fA-F]{24}$/) ? id : null },
                { offerId: id }
            ]
        }).lean();

        if (!task) {
            return res.status(404).json({ success: false, message: 'Task not found' });
        }

        return res.json({ success: true, data: task });
    } catch (err) {
        console.error('❌ Error fetching task details via API:', err);
        return res.status(500).json({ success: false, message: err.message || 'Internal Server Error' });
    }
});

// 8.3 Add New Task (POST /api/integrations/tasks)
router.post('/tasks', validateApiKey('tasks_create'), async (req, res) => {
    try {
        const b = req.body || {};

        if (!b.offerName || String(b.offerName).trim() === '') {
            return res.status(400).json({ success: false, message: 'Field offerName is required' });
        }
        if (!b.imagePath || String(b.imagePath).trim() === '') {
            return res.status(400).json({ success: false, message: 'Field imagePath is required' });
        }

        // Parse offerDescription
        let desc = [];
        if (Array.isArray(b.offerDescription)) {
            desc = b.offerDescription.map(s => String(s || '').trim()).filter(Boolean);
        } else if (typeof b.offerDescription === 'string') {
            desc = b.offerDescription.split(/[\n,]+/).map(s => s.trim()).filter(Boolean);
        }
        if (desc.length === 0) {
            desc = ['Complete the required instructions in the app', 'Submit proof to receive coins'];
        }

        // Parse countries
        let countries = ['ALL'];
        if (Array.isArray(b.countries) && b.countries.length > 0) {
            countries = b.countries.map(c => String(c).trim().toUpperCase()).filter(Boolean);
        } else if (typeof b.countries === 'string' && b.countries.trim()) {
            countries = b.countries.split(/[\n,]+/).map(c => c.trim().toUpperCase()).filter(Boolean);
        }

        // Auto generate offerId if omitted
        let offerId = String(b.offerId || '').trim();
        if (!offerId) {
            offerId = 'dt_' + Date.now() + '_' + crypto.randomBytes(3).toString('hex');
        }

        // Generate secretKey
        const secretKey = 'dp_sec_' + crypto.randomBytes(16).toString('hex');

        const newTask = new DailyTask({
            offerId,
            offerName: String(b.offerName).trim(),
            provider: String(b.provider || 'DailyTask').trim(),
            offerType: String(b.offerType || 'DailyTask').trim(),
            offerCategory: String(b.offerCategory || 'App').trim(),
            imagePath: String(b.imagePath).trim(),
            bannerPath: String(b.bannerPath || '').trim(),
            clickUrl: String(b.clickUrl || '').trim(),
            coins: Number(b.coins) || 0,
            payout: Number(b.payout) || 0,
            offerDescription: desc,
            offerDisclaimer: Array.isArray(b.offerDisclaimer) ? b.offerDisclaimer : (b.offerDisclaimer ? [b.offerDisclaimer] : []),
            subDescription: String(b.subDescription || '').trim(),
            countries,
            trackingTime: Number(b.trackingTime) || 0,
            dailyCapLimit: Number(b.dailyCapLimit) || 0,
            lifetimeCapLimit: Number(b.lifetimeCapLimit) || 0,
            dailyCapCount: 0,
            postbackCount: 0,
            packageName: String(b.packageName || '').trim(),
            packageEnabled: b.packageEnabled === true || b.packageEnabled === 'true',
            dailyReset: b.dailyReset === true || b.dailyReset === 'true',
            screenshotVerificationEnabled: b.screenshotVerificationEnabled === true || b.screenshotVerificationEnabled === 'true',
            events: Array.isArray(b.events) ? b.events : [],
            color: String(b.color || '#2563eb').trim(),
            rating: String(b.rating || '4.5').trim(),
            downloads: String(b.downloads || '10K+').trim(),
            watchTutorial: String(b.watchTutorial || '').trim(),
            secretKey: b.secretKey || secretKey
        });

        await newTask.save();
        try { await cacheService.delPattern('tasks:*'); } catch (_) { }
        try { await cacheService.del('global:appData'); } catch (_) { }

        return res.status(201).json({
            success: true,
            message: 'Task created successfully',
            data: newTask
        });
    } catch (err) {
        console.error('❌ Error creating task via API:', err);
        if (err && err.code === 11000) {
            return res.status(409).json({ success: false, message: 'An offer with this offerId already exists.' });
        }
        return res.status(500).json({ success: false, message: err.message || 'Internal Server Error' });
    }
});

// 8.4 Edit Task (PUT /api/integrations/tasks/:id or PATCH)
async function handleUpdateTask(req, res) {
    try {
        const id = req.params.id;
        const b = req.body || {};

        const filter = {
            $or: [
                { _id: id.match(/^[0-9a-fA-F]{24}$/) ? id : null },
                { offerId: id }
            ]
        };

        const existing = await DailyTask.findOne(filter);
        if (!existing) {
            return res.status(404).json({ success: false, message: 'Task not found' });
        }

        if (b.offerName !== undefined) existing.offerName = String(b.offerName).trim();
        if (b.provider !== undefined) existing.provider = String(b.provider).trim();
        if (b.offerType !== undefined) existing.offerType = String(b.offerType).trim();
        if (b.offerCategory !== undefined) existing.offerCategory = String(b.offerCategory).trim();
        if (b.imagePath !== undefined) existing.imagePath = String(b.imagePath).trim();
        if (b.bannerPath !== undefined) existing.bannerPath = String(b.bannerPath).trim();
        if (b.clickUrl !== undefined) existing.clickUrl = String(b.clickUrl).trim();
        if (b.coins !== undefined) existing.coins = Number(b.coins) || 0;
        if (b.payout !== undefined) existing.payout = Number(b.payout) || 0;
        if (b.trackingTime !== undefined) existing.trackingTime = Number(b.trackingTime) || 0;
        if (b.dailyCapLimit !== undefined) existing.dailyCapLimit = Number(b.dailyCapLimit) || 0;
        if (b.lifetimeCapLimit !== undefined) existing.lifetimeCapLimit = Number(b.lifetimeCapLimit) || 0;
        if (b.subDescription !== undefined) existing.subDescription = String(b.subDescription).trim();
        if (b.rating !== undefined) existing.rating = String(b.rating).trim();
        if (b.downloads !== undefined) existing.downloads = String(b.downloads).trim();
        if (b.watchTutorial !== undefined) existing.watchTutorial = String(b.watchTutorial).trim();
        if (b.color !== undefined) existing.color = String(b.color).trim();
        if (b.packageName !== undefined) existing.packageName = String(b.packageName).trim();
        if (b.packageEnabled !== undefined) existing.packageEnabled = b.packageEnabled === true || b.packageEnabled === 'true';
        if (b.dailyReset !== undefined) existing.dailyReset = b.dailyReset === true || b.dailyReset === 'true';
        if (b.screenshotVerificationEnabled !== undefined) existing.screenshotVerificationEnabled = b.screenshotVerificationEnabled === true || b.screenshotVerificationEnabled === 'true';

        if (b.offerDescription !== undefined) {
            if (Array.isArray(b.offerDescription)) {
                existing.offerDescription = b.offerDescription.map(s => String(s || '').trim()).filter(Boolean);
            } else if (typeof b.offerDescription === 'string') {
                existing.offerDescription = b.offerDescription.split(/[\n,]+/).map(s => s.trim()).filter(Boolean);
            }
        }
        if (b.offerDisclaimer !== undefined) {
            existing.offerDisclaimer = Array.isArray(b.offerDisclaimer) ? b.offerDisclaimer : (b.offerDisclaimer ? [b.offerDisclaimer] : []);
        }
        if (b.countries !== undefined) {
            if (Array.isArray(b.countries)) {
                existing.countries = b.countries.map(c => String(c).trim().toUpperCase()).filter(Boolean);
            } else if (typeof b.countries === 'string') {
                existing.countries = b.countries.split(/[\n,]+/).map(c => c.trim().toUpperCase()).filter(Boolean);
            }
        }
        if (b.events !== undefined && Array.isArray(b.events)) {
            existing.events = b.events;
        }

        await existing.save();
        try { await cacheService.delPattern('tasks:*'); } catch (_) { }
        try { await cacheService.del('global:appData'); } catch (_) { }

        return res.json({
            success: true,
            message: 'Task updated successfully',
            data: existing
        });
    } catch (err) {
        console.error('❌ Error updating task via API:', err);
        return res.status(500).json({ success: false, message: err.message || 'Internal Server Error' });
    }
}

router.put('/tasks/:id', validateApiKey('tasks_update'), handleUpdateTask);
router.patch('/tasks/:id', validateApiKey('tasks_update'), handleUpdateTask);

// 8.5 Delete Task (DELETE /api/integrations/tasks/:id)
router.delete('/tasks/:id', validateApiKey('tasks_delete'), async (req, res) => {
    try {
        const id = req.params.id;
        const filter = {
            $or: [
                { _id: id.match(/^[0-9a-fA-F]{24}$/) ? id : null },
                { offerId: id }
            ]
        };

        const deleted = await DailyTask.findOneAndDelete(filter);
        if (!deleted) {
            return res.status(404).json({ success: false, message: 'Task not found' });
        }

        try { await cacheService.delPattern('tasks:*'); } catch (_) { }
        try { await cacheService.del('global:appData'); } catch (_) { }

        return res.json({
            success: true,
            message: 'Task deleted successfully',
            deletedOfferId: deleted.offerId
        });
    } catch (err) {
        console.error('❌ Error deleting task via API:', err);
        return res.status(500).json({ success: false, message: err.message || 'Internal Server Error' });
    }
});

// =========================================================================
// 9. READ & EARN ARTICLES API
// =========================================================================
router.get('/read-earn', validateApiKey('read_earn_manage'), async (req, res) => {
    try {
        const doc = await ReadEarn.findOne().lean();
        return res.json({
            success: true,
            limits: doc?.limits || 0,
            enabled: doc?.enabled !== false,
            data: doc?.urlsList || []
        });
    } catch (err) {
        return res.status(500).json({ success: false, message: err.message });
    }
});

router.post('/read-earn', validateApiKey('read_earn_manage'), async (req, res) => {
    try {
        const { url, payout, trackingTime, verificationEnabled, verificationTitle, verificationDomain } = req.body;
        if (!url) return res.status(400).json({ success: false, message: 'URL is required' });

        let doc = await ReadEarn.findOne();
        if (!doc) doc = new ReadEarn({ limits: 10, urlsList: [] });

        doc.urlsList.push({
            url: String(url).trim(),
            payout: Number(payout) || 0,
            trackingTime: Number(trackingTime) || 0,
            verificationEnabled: verificationEnabled === true || verificationEnabled === 'true',
            verificationTitle: String(verificationTitle || '').trim(),
            verificationDomain: String(verificationDomain || '').trim()
        });

        await doc.save();
        try { await cacheService.del('global:appData'); } catch (_) { }
        return res.status(201).json({ success: true, message: 'Article URL added', data: doc.urlsList[doc.urlsList.length - 1] });
    } catch (err) {
        return res.status(500).json({ success: false, message: err.message });
    }
});

router.delete('/read-earn/:id', validateApiKey('read_earn_manage'), async (req, res) => {
    try {
        const doc = await ReadEarn.findOne();
        if (!doc) return res.status(404).json({ success: false, message: 'ReadEarn config not found' });
        doc.urlsList = doc.urlsList.filter(u => u._id.toString() !== req.params.id);
        await doc.save();
        try { await cacheService.del('global:appData'); } catch (_) { }
        return res.json({ success: true, message: 'Article removed' });
    } catch (err) {
        return res.status(500).json({ success: false, message: err.message });
    }
});

// =========================================================================
// 10. GIVEAWAYS API
// =========================================================================
router.get('/giveaways', validateApiKey('giveaways_manage'), async (req, res) => {
    try {
        const giveaways = await Giveaway.find().sort({ createdAt: -1 }).lean();
        return res.json({ success: true, data: giveaways });
    } catch (err) {
        return res.status(500).json({ success: false, message: err.message });
    }
});

router.post('/giveaways', validateApiKey('giveaways_manage'), async (req, res) => {
    try {
        const b = req.body;
        if (!b.title) return res.status(400).json({ success: false, message: 'Title is required' });

        const giveaway = new Giveaway({
            giveawayId: b.giveawayId || 'gw_' + Date.now() + '_' + crypto.randomBytes(3).toString('hex'),
            title: String(b.title).trim(),
            description: String(b.description || '').trim(),
            image: String(b.image || '').trim(),
            prizeCoins: Number(b.prizeCoins) || 100,
            totalSlots: Number(b.totalSlots) || 100,
            endDate: b.endDate ? new Date(b.endDate) : new Date(Date.now() + 86400000 * 7),
            status: 'active'
        });
        await giveaway.save();
        return res.status(201).json({ success: true, message: 'Giveaway created', data: giveaway });
    } catch (err) {
        return res.status(500).json({ success: false, message: err.message });
    }
});

router.delete('/giveaways/:id', validateApiKey('giveaways_manage'), async (req, res) => {
    try {
        const id = req.params.id;
        await Giveaway.findOneAndDelete({
            $or: [
                { _id: id.match(/^[0-9a-fA-F]{24}$/) ? id : null },
                { giveawayId: id }
            ]
        });
        return res.json({ success: true, message: 'Giveaway deleted' });
    } catch (err) {
        return res.status(500).json({ success: false, message: err.message });
    }
});

// =========================================================================
// 11. PROMO CODES API
// =========================================================================
router.get('/promo-codes', validateApiKey('promo_codes_manage'), async (req, res) => {
    try {
        const codes = await PromoCode.find().sort({ createdAt: -1 }).lean();
        return res.json({ success: true, data: codes });
    } catch (err) {
        return res.status(500).json({ success: false, message: err.message });
    }
});

router.post('/promo-codes', validateApiKey('promo_codes_manage'), async (req, res) => {
    try {
        const { code, reward, coins, maxRedemptions, appName } = req.body;
        if (!code) return res.status(400).json({ success: false, message: 'Code is required' });

        const FirebaseService = require('../admin/models/firebaseService');
        let targetApp = '';
        if (appName) {
            const rawApp = String(appName).trim();
            const serviceDoc = await FirebaseService.findOne({
                $or: [
                    { appName: rawApp },
                    { displayName: rawApp },
                    { appName: rawApp.toLowerCase() },
                    { displayName: new RegExp(`^${rawApp}$`, 'i') }
                ]
            }).lean();
            targetApp = (serviceDoc && serviceDoc.appName) ? serviceDoc.appName : rawApp;
        }
        if (!targetApp) {
            const activeService = await FirebaseService.findOne({ prioritized: true }).lean()
                || await FirebaseService.findOne({}).lean();
            if (activeService && activeService.appName) {
                targetApp = activeService.appName;
            }
        }

        const rewardCoins = Number(reward || coins) || 0;
        const promo = new PromoCode({
            appName: targetApp || appName,
            code: String(code).trim().toUpperCase(),
            reward: rewardCoins,
            maxRedemptions: Number(maxRedemptions) || 100,
            active: true
        });
        await promo.save();
        return res.status(201).json({ success: true, message: 'Promo code created', data: promo });
    } catch (err) {
        return res.status(500).json({ success: false, message: err.message });
    }
});

router.delete('/promo-codes/:id', validateApiKey('promo_codes_manage'), async (req, res) => {
    try {
        const id = req.params.id;
        await PromoCode.findOneAndDelete({
            $or: [
                { _id: id.match(/^[0-9a-fA-F]{24}$/) ? id : null },
                { code: String(id).toUpperCase() }
            ]
        });
        return res.json({ success: true, message: 'Promo code deleted' });
    } catch (err) {
        return res.status(500).json({ success: false, message: err.message });
    }
});

// ==========================================
// 🚀 CREATOR / REFERRAL CODES AUTO-SYNC (INVITE HUB)
// ==========================================
router.post('/referral-codes', validateApiKey('referral_codes_manage'), async (req, res) => {
    try {
        await connectMongo();
        const { creatorName, referCode, email, channelName, appName } = req.body;
        if (!referCode) {
            return res.status(400).json({ success: false, message: 'referCode is required' });
        }

        const cleanCode = String(referCode).trim().toUpperCase();
        if (!/^[A-Z0-9_-]{3,20}$/.test(cleanCode)) {
            return res.status(400).json({ success: false, message: 'Invalid referCode format. Use 3-20 letters/numbers.' });
        }

        const Promoter = require('../admin/models/promoter');
        const FirebaseService = require('../admin/models/firebaseService');

        // Dynamically find the actual app from FirebaseService in MongoDB
        let targetApp = '';
        if (appName) {
            const rawApp = String(appName).trim();
            const serviceDoc = await FirebaseService.findOne({
                $or: [
                    { appName: rawApp },
                    { displayName: rawApp },
                    { appName: rawApp.toLowerCase() },
                    { displayName: new RegExp(`^${rawApp}$`, 'i') }
                ]
            }).lean();
            if (serviceDoc && serviceDoc.appName) {
                targetApp = serviceDoc.appName;
            } else {
                targetApp = rawApp;
            }
        }

        // If no appName provided, fetch active/primary service directly from FirebaseService
        if (!targetApp) {
            const activeService = await FirebaseService.findOne({ prioritized: true }).lean()
                || await FirebaseService.findOne({}).lean();
            if (activeService && activeService.appName) {
                targetApp = activeService.appName;
            }
        }

        // Helper to register promoter records for the actual app
        const linkPromoterAccount = async (targetUser) => {
            try {
                if (!targetUser.isPromoter) {
                    targetUser.isPromoter = true;
                    await targetUser.save();
                }

                if (targetApp) {
                    await Promoter.findOneAndUpdate(
                        { userId: targetUser.userId, app: targetApp },
                        {
                            userId: targetUser.userId,
                            app: targetApp,
                            channelName: channelName || creatorName || 'Invite Hub Partner',
                            promoDate: new Date()
                        },
                        { upsert: true, new: true }
                    );
                }
            } catch (pErr) {
                console.error('⚠️ Warning linking promoter in integration route:', pErr.message);
            }
        };

        // 1. Check if user already exists with this referral code
        let existingUser = await User.findOne({
            $or: [
                { referralCode: cleanCode },
                { referCode: cleanCode }
            ]
        });

        if (existingUser) {
            if (creatorName && (!existingUser.name || existingUser.name.startsWith('Creator '))) {
                existingUser.name = creatorName;
                existingUser.displayName = creatorName;
            }
            await linkPromoterAccount(existingUser);

            return res.json({
                success: true,
                message: 'Referral code already active & linked to Promoters in Game Dost',
                data: {
                    userId: existingUser.userId,
                    referCode: existingUser.referralCode,
                    name: existingUser.displayName || existingUser.name || creatorName,
                    isPromoter: true
                }
            });
        }

        // 2. Check if a creator account with email exists, or update it
        const creatorEmail = email || `${cleanCode.toLowerCase()}@creator.zodplaygames.com`;
        let userByEmail = await User.findOne({ email: creatorEmail.toLowerCase() });

        if (userByEmail) {
            userByEmail.referralCode = cleanCode;
            userByEmail.referCode = cleanCode;
            if (creatorName) {
                userByEmail.name = creatorName;
                userByEmail.displayName = creatorName;
            }
            await userByEmail.save();
            await linkPromoterAccount(userByEmail);

            return res.json({
                success: true,
                message: 'Existing user updated with referral code & added to Promoters',
                data: {
                    userId: userByEmail.userId,
                    referCode: cleanCode,
                    name: userByEmail.displayName || userByEmail.name,
                    isPromoter: true
                }
            });
        }

        // 3. Create new dedicated Creator account in MongoDB
        const newCreator = new User({
            userId: 'creator_' + cleanCode.toLowerCase() + '_' + Date.now().toString(36),
            name: creatorName || ('Creator ' + cleanCode),
            displayName: creatorName || ('Creator ' + cleanCode),
            email: creatorEmail.toLowerCase(),
            referralCode: cleanCode,
            referCode: cleanCode,
            isGuest: false,
            isBlocked: false,
            isPromoter: true,
            source: 'invite_hub'
        });
        await newCreator.save();
        await linkPromoterAccount(newCreator);

        return res.status(201).json({
            success: true,
            message: 'Referral code registered successfully & added to Promoters!',
            data: {
                userId: newCreator.userId,
                referCode: cleanCode,
                name: newCreator.displayName || newCreator.name,
                isPromoter: true
            }
        });
    } catch (err) {
        console.error('❌ Error creating referral code in integrationRoutes:', err);
        return res.status(500).json({ success: false, message: err.message });
    }
});

// GET stats for a specific refer code
router.get('/referral-codes/:code/stats', validateApiKey('referral_codes_manage'), async (req, res) => {
    try {
        await connectMongo();
        const code = String(req.params.code).trim().toUpperCase();
        const creatorUser = await User.findOne({
            $or: [{ referralCode: code }, { referCode: code }, { userId: code }]
        });

        if (!creatorUser) {
            return res.status(404).json({ success: false, message: 'Referral code not found' });
        }

        const totalReferred = await User.countDocuments({
            $or: [
                { referredBy: creatorUser.userId },
                { 'upline.0': creatorUser.userId }
            ]
        });

        return res.json({
            success: true,
            referCode: code,
            userId: creatorUser.userId,
            totalInstalls: totalReferred,
            creatorName: creatorUser.displayName || creatorUser.name || ''
        });
    } catch (err) {
        return res.status(500).json({ success: false, message: err.message });
    }
});

// ==================================================================================
// EXTERNAL INTEGRATION: COIN DEDUCTION (DEBIT) ENDPOINT
// ==================================================================================
router.post(['/deduct-coins', '/integrations/deduct-coins'], integrationRateLimiter, validateApiKey('coins_deduct'), async (req, res) => {
    try {
        await connectMongo();

        let { userId, coins, remark, reason, orderId, transId, offerId, appName } = req.body || {};

        // 1. Sanitize Inputs
        userId = sanitizeString(userId);
        remark = sanitizeString(remark || reason || 'Coins Deducted');
        orderId = sanitizeString(orderId || transId || '');
        offerId = sanitizeString(offerId || '');
        appName = sanitizeString(appName || 'gamedost');

        // 2. Validate userId
        if (!userId) {
            return res.status(400).json({
                success: false,
                message: 'userId is required and must be a non-empty string'
            });
        }

        // 3. Validate coins (positive integer between 1 and 1,000,000)
        const coinsNum = Number(coins);
        if (!Number.isInteger(coinsNum) || coinsNum < 1 || coinsNum > 1000000) {
            return res.status(400).json({
                success: false,
                message: 'coins must be a valid positive integer between 1 and 1,000,000'
            });
        }

        // 4. Idempotency Check (if orderId is provided)
        if (orderId) {
            const existingTxn = await RewardHistory.findOne({
                $or: [
                    { orderId: orderId },
                    { transId: orderId }
                ]
            }).lean();

            if (existingTxn) {
                return res.status(409).json({
                    success: false,
                    message: 'Duplicate transaction: orderId has already been processed',
                    orderId: orderId,
                    existingTransaction: {
                        coins: existingTxn.coins,
                        provider: existingTxn.provider,
                        timestamp: existingTxn.timestamp || existingTxn.createdAt
                    }
                });
            }
        }

        // 5. Generate final unique transaction ID if not provided
        const finalTxnId = orderId || `txn_deduct_${Date.now()}_${crypto.randomBytes(4).toString('hex')}`;

        // 6. Check if user exists
        const user = await User.findOne({
            $or: [{ userId: userId }, { userId: new RegExp(`^${userId}$`, 'i') }]
        });

        if (!user) {
            return res.status(404).json({
                success: false,
                message: `User not found with userId: ${userId}`
            });
        }

        const canonicalUserId = user.userId;

        // 7. Atomic Balance Check & Deduction
        const deductedUser = await User.findOneAndUpdate(
            {
                userId: canonicalUserId,
                coins: { $gte: coinsNum }
            },
            {
                $inc: { coins: -coinsNum },
                $set: { lastActiveAt: new Date() }
            },
            { returnDocument: 'after' }
        );

        if (!deductedUser) {
            return res.status(400).json({
                success: false,
                message: 'Insufficient wallet balance',
                currentBalance: Number(user.coins || 0),
                requestedDeduction: coinsNum
            });
        }

        // 8. Create RewardHistory Entry
        const historyRecord = await RewardHistory.create({
            appName: appName || user.appName || 'gamedost',
            userId: canonicalUserId,
            provider: remark,
            coins: -coinsNum,
            rewardType: 'coin',
            orderId: finalTxnId,
            offerId: offerId || null,
            transId: finalTxnId,
            reason: remark,
            timestamp: new Date()
        });

        return res.status(200).json({
            success: true,
            message: 'Coins deducted successfully',
            transactionId: finalTxnId,
            userId: canonicalUserId,
            coinsDeducted: coinsNum,
            remainingCoins: deductedUser.coins,
            remark: remark,
            offerId: offerId || null,
            timestamp: historyRecord.timestamp || new Date()
        });

    } catch (err) {
        console.error('❌ Error in deduct-coins integration API:', err);
        return res.status(500).json({ success: false, message: 'Internal Server Error' });
    }
});

// ==================================================================================
// EXTERNAL INTEGRATION: COIN CREDIT (ADD) ENDPOINT
// ==================================================================================
router.post(['/credit-coins', '/integrations/credit-coins'], integrationRateLimiter, validateApiKey('coins_credit'), async (req, res) => {
    try {
        await connectMongo();

        let { userId, coins, remark, reason, provider, offerName, taskName, source, title, name, orderId, transId, offerId, appName } = req.body || {};

        // 1. Sanitize Inputs
        userId = sanitizeString(userId);
        const integrationKeyName = sanitizeString(req.apiKeyDoc?.name || '');
        const explicitLabel = sanitizeString(provider || offerName || taskName || source || title || name || remark || reason || '');
        const finalProvider = (explicitLabel && explicitLabel !== 'Coins Credited')
            ? explicitLabel
            : (integrationKeyName || explicitLabel || 'Coins Credited');
        const finalReason = sanitizeString(reason || remark || finalProvider);
        remark = finalProvider;
        orderId = sanitizeString(orderId || transId || '');
        offerId = sanitizeString(offerId || '');
        appName = sanitizeString(appName || 'gamedost');

        // 2. Validate userId
        if (!userId) {
            return res.status(400).json({
                success: false,
                message: 'userId is required and must be a non-empty string'
            });
        }

        // 3. Validate coins (positive integer between 1 and 1,000,000)
        const coinsNum = Number(coins);
        if (!Number.isInteger(coinsNum) || coinsNum < 1 || coinsNum > 1000000) {
            return res.status(400).json({
                success: false,
                message: 'coins must be a valid positive integer between 1 and 1,000,000'
            });
        }

        // 4. Idempotency Check (if orderId is provided)
        if (orderId) {
            const existingTxn = await RewardHistory.findOne({
                $or: [
                    { orderId: orderId },
                    { transId: orderId }
                ]
            }).lean();

            if (existingTxn) {
                return res.status(409).json({
                    success: false,
                    message: 'Duplicate transaction: orderId has already been processed',
                    orderId: orderId,
                    existingTransaction: {
                        coins: existingTxn.coins,
                        provider: existingTxn.provider,
                        timestamp: existingTxn.timestamp || existingTxn.createdAt
                    }
                });
            }
        }

        // 5. Generate final unique transaction ID if not provided
        const finalTxnId = orderId || `txn_credit_${Date.now()}_${crypto.randomBytes(4).toString('hex')}`;

        // 6. Check if user exists
        const user = await User.findOne({
            $or: [{ userId: userId }, { userId: new RegExp(`^${userId}$`, 'i') }]
        });

        if (!user) {
            return res.status(404).json({
                success: false,
                message: `User not found with userId: ${userId}`
            });
        }

        const canonicalUserId = user.userId;

        // 7. Atomic Addition
        const creditedUser = await User.findOneAndUpdate(
            { userId: canonicalUserId },
            {
                $inc: { coins: coinsNum, totalCoins: coinsNum },
                $set: { lastActiveAt: new Date() }
            },
            { returnDocument: 'after' }
        );

        // 8. Create RewardHistory Entry
        const historyRecord = await RewardHistory.create({
            appName: appName || user.appName || 'gamedost',
            userId: canonicalUserId,
            provider: remark,
            coins: coinsNum,
            rewardType: 'coin',
            orderId: finalTxnId,
            offerId: offerId || null,
            transId: finalTxnId,
            reason: finalReason,
            timestamp: new Date()
        });

        // 9. Send Push Notification to User (non-blocking)
        try {
            const { sendNotificationViaApi } = require('../admin/middlewares/send-notification-api');
            if (typeof sendNotificationViaApi === 'function') {
                const notifProvider = /super[\s_-]?offer/i.test(remark)
                    ? (remark.replace(/\s*\([^)]*\)\s*$/g, '').trim() || 'Super Offer')
                    : remark;
                sendNotificationViaApi({
                    title: `${coinsNum} Coins Credited! 🎉`,
                    body: `You received +${coinsNum} coins from ${notifProvider}.`,
                    userId: canonicalUserId,
                    data: {
                        type: 'reward',
                        provider: notifProvider,
                        coins: String(coinsNum),
                        orderId: finalTxnId
                    }
                }).catch(notifErr => console.error('⚠️ Credit-coins push notification warning:', notifErr.message));
            }
        } catch (notifInitErr) {
            console.error('⚠️ Credit-coins notification init warning:', notifInitErr.message);
        }

        return res.status(200).json({
            success: true,
            message: 'Coins credited successfully',
            transactionId: finalTxnId,
            userId: canonicalUserId,
            coinsCredited: coinsNum,
            remainingCoins: creditedUser.coins,
            remark: remark,
            offerId: offerId || null,
            timestamp: historyRecord.timestamp || new Date()
        });

    } catch (err) {
        console.error('❌ Error in credit-coins integration API:', err);
        return res.status(500).json({ success: false, message: 'Internal Server Error' });
    }
});

// ==========================================
// 💳 WALLET MANAGEMENT DEVELOPER APIs
// ==========================================
function parseWalletBool(val) {
    if (typeof val === 'boolean') return val;
    if (val === 'true' || val === '1' || val === 1) return true;
    if (val === 'false' || val === '0' || val === 0) return false;
    return null;
}

function normalizeWalletMethodPayload(body = {}) {
    const updates = {};
    const has = (k) => Object.prototype.hasOwnProperty.call(body, k);

    if (has('enabled')) {
        const b = parseWalletBool(body.enabled);
        if (b === null) return { ok: false, message: 'enabled must be boolean' };
        updates.enabled = b;
    }
    if (has('autoPayment')) {
        const b = parseWalletBool(body.autoPayment);
        if (b === null) return { ok: false, message: 'autoPayment must be boolean' };
        updates.autoPayment = b;
    }
    if (has('instantThresholdEnabled')) {
        const b = parseWalletBool(body.instantThresholdEnabled);
        if (b === null) return { ok: false, message: 'instantThresholdEnabled must be boolean' };
        updates.instantThresholdEnabled = b;
    }
    if (has('instantThresholdLimit')) {
        const limit = Number(body.instantThresholdLimit);
        if (!Number.isFinite(limit) || limit < 0) return { ok: false, message: 'instantThresholdLimit must be >= 0' };
        updates.instantThresholdLimit = limit;
    }
    if (has('title')) {
        const title = String(body.title || '').trim();
        if (!title) return { ok: false, message: 'title cannot be empty' };
        updates.title = title;
    }
    if (has('image')) updates.image = String(body.image || '').trim();
    if (has('symbol')) updates.symbol = String(body.symbol || '').trim();
    if (has('rank')) {
        const rank = Number(body.rank);
        if (!Number.isFinite(rank) || rank < 0) return { ok: false, message: 'rank must be >= 0' };
        updates.rank = Math.trunc(rank);
    }
    if (has('country')) {
        updates.country = Array.isArray(body.country)
            ? body.country.map(c => String(c || '').trim().toUpperCase()).filter(Boolean)
            : String(body.country || '').split(',').map(c => c.trim().toUpperCase()).filter(Boolean);
    }
    if (has('ex_country')) {
        updates.ex_country = Array.isArray(body.ex_country)
            ? body.ex_country.map(c => String(c || '').trim().toUpperCase()).filter(Boolean)
            : String(body.ex_country || '').split(',').map(c => c.trim().toUpperCase()).filter(Boolean);
    }
    if (has('validators')) {
        updates.validators = Array.isArray(body.validators) ? body.validators.map(v => String(v || '').trim()).filter(Boolean) : [];
    }
    if (has('hints') && body.hints && typeof body.hints === 'object') {
        updates.hints = body.hints;
    }
    return { ok: true, updates };
}

async function clearWalletCaches() {
    try { await cacheService.del('global:appData'); } catch (_) { }
    try { await cacheService.delPattern('wallet:methods:*'); } catch (_) { }
    try { await cacheService.delPattern('wallet:*'); } catch (_) { }
}

// 1. GET /wallet/catalog — Fetch Wallet Settings & Catalog Methods
router.get('/wallet/catalog', integrationRateLimiter, validateApiKey('wallet_manage'), async (req, res) => {
    try {
        await connectMongo();
        const appName = String(req.query.appName || req.query.selectedApp || '').trim();
        const methodId = String(req.query.methodId || '').trim();

        const query = {};
        if (appName) query.appName = { $regex: new RegExp(`^${appName.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}$`, 'i') };
        if (methodId) query.methodId = { $regex: new RegExp(`^${methodId.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}$`, 'i') };

        const [appDataDoc, methods] = await Promise.all([
            AppData.findOne({ key: 'appData' }).lean(),
            WalletCatalog.find(query).sort({ rank: 1, createdAt: 1 }).lean(),
        ]);

        const cfg = appDataDoc?.config || {};
        return res.json({
            success: true,
            settings: {
                dailyMaxPayout: Number(cfg.dailyMaxPayout ?? appDataDoc?.dailyMaxPayout ?? 0),
                masterForcePendingWithdraw: Boolean(cfg.masterForcePendingWithdraw),
                instantThreshold: cfg.instantThreshold || { enabled: false, limit: 0 },
                premiumPay: cfg.premiumPay || { enabled: false, minSuccessRedeems: 3 },
                redeemCheck: cfg.redeemCheck || { enabled: false, rules: [] },
                hideDenomination: cfg.hideDenomination || { enabled: false, thresholdPercent: 99, hideCount: 1, hideMode: 'hide', redeemCondition: 'always', targetRedeemCount: 0 },
            },
            count: methods.length,
            methods,
        });
    } catch (err) {
        console.error('❌ Integration GET /wallet/catalog error:', err);
        return res.status(500).json({ success: false, message: 'Failed to fetch wallet catalog' });
    }
});

// 2. POST /wallet/settings — Update Global Wallet Limits & Rules
router.post('/wallet/settings', integrationRateLimiter, validateApiKey('wallet_manage'), async (req, res) => {
    try {
        await connectMongo();
        const body = req.body || {};
        const appDataDoc = await AppData.findOne({ key: 'appData' }).lean();
        const existing = appDataDoc?.config || {};
        const updatedConfig = { ...existing };

        if (body.dailyMaxPayout !== undefined) {
            updatedConfig.dailyMaxPayout = Math.max(0, parseInt(body.dailyMaxPayout, 10) || 0);
        }
        if (body.masterForcePendingWithdraw !== undefined) {
            updatedConfig.masterForcePendingWithdraw = Boolean(parseWalletBool(body.masterForcePendingWithdraw));
        }
        if (body.instantThreshold !== undefined) {
            updatedConfig.instantThreshold = {
                enabled: Boolean(parseWalletBool(body.instantThreshold?.enabled)),
                limit: Math.max(0, Number(body.instantThreshold?.limit) || 0),
            };
        }
        if (body.premiumPay !== undefined) {
            updatedConfig.premiumPay = {
                enabled: Boolean(parseWalletBool(body.premiumPay?.enabled)),
                minSuccessRedeems: Math.max(1, parseInt(body.premiumPay?.minSuccessRedeems, 10) || 3),
            };
        }
        if (body.redeemCheck !== undefined) {
            updatedConfig.redeemCheck = {
                enabled: Boolean(parseWalletBool(body.redeemCheck?.enabled)),
                rules: Array.isArray(body.redeemCheck?.rules)
                    ? body.redeemCheck.rules.map(r => ({
                        taskKey: String(r.taskKey || '').trim(),
                        taskName: String(r.taskName || r.taskKey || '').trim(),
                        icon: String(r.icon || '').trim(),
                        minCount: Math.max(1, parseInt(r.minCount, 10) || 1),
                        errorMessage: String(r.errorMessage || '').trim() || `Please complete ${r.taskName || r.taskKey} before redeeming`,
                        enabled: Boolean(parseWalletBool(r.enabled) ?? true),
                    })).filter(r => r.taskKey)
                    : [],
            };
        }
        if (body.hideDenomination !== undefined) {
            const hd = body.hideDenomination || {};
            updatedConfig.hideDenomination = {
                enabled: Boolean(parseWalletBool(hd.enabled)),
                thresholdPercent: Math.min(100, Math.max(1, parseFloat(hd.thresholdPercent) || 99)),
                hideCount: Math.max(1, parseInt(hd.hideCount, 10) || 1),
                hideMode: hd.hideMode === 'out_of_stock' ? 'out_of_stock' : 'hide',
                redeemCondition: ['always', 'exact_redeems', 'max_redeems', 'min_redeems'].includes(hd.redeemCondition) ? hd.redeemCondition : 'always',
                targetRedeemCount: Math.max(0, parseInt(hd.targetRedeemCount, 10) || 0),
            };
        }

        await AppData.findOneAndUpdate(
            { key: 'appData' },
            {
                config: updatedConfig,
                ...(updatedConfig.dailyMaxPayout !== undefined ? { dailyMaxPayout: updatedConfig.dailyMaxPayout } : {}),
                updatedAt: new Date(),
            },
            { upsert: true }
        );
        await clearWalletCaches();

        return res.json({
            success: true,
            message: 'Wallet settings updated successfully',
            settings: {
                dailyMaxPayout: updatedConfig.dailyMaxPayout || 0,
                masterForcePendingWithdraw: Boolean(updatedConfig.masterForcePendingWithdraw),
                instantThreshold: updatedConfig.instantThreshold || {},
                premiumPay: updatedConfig.premiumPay || {},
                redeemCheck: updatedConfig.redeemCheck || {},
                hideDenomination: updatedConfig.hideDenomination || {},
            },
        });
    } catch (err) {
        console.error('❌ Integration POST /wallet/settings error:', err);
        return res.status(500).json({ success: false, message: 'Failed to update wallet settings' });
    }
});

// 3. POST /wallet/method — Create or Update a Wallet Method
router.post('/wallet/method', integrationRateLimiter, validateApiKey('wallet_manage'), async (req, res) => {
    try {
        await connectMongo();
        const body = req.body || {};
        const selectedApp = String(body.selectedApp || body.appName || 'gamedost').trim();
        const methodId = String(body.methodId || '').trim();
        if (!methodId) return res.status(400).json({ success: false, message: 'methodId is required' });

        const normalized = normalizeWalletMethodPayload(body);
        if (!normalized.ok) return res.status(400).json({ success: false, message: normalized.message });
        if (!Object.keys(normalized.updates).length) {
            return res.status(400).json({ success: false, message: 'No valid fields to update' });
        }

        let methodDoc = await WalletCatalog.findOne({
            appName: { $regex: new RegExp(`^${selectedApp.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}$`, 'i') },
            methodId: { $regex: new RegExp(`^${methodId.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}$`, 'i') },
        });

        if (!methodDoc) {
            methodDoc = await WalletCatalog.create({
                appName: selectedApp,
                methodId,
                title: methodId,
                enabled: true,
                autoPayment: false,
                instantThresholdEnabled: false,
                instantThresholdLimit: 0,
                image: '',
                rank: 0,
                country: ['GLOBAL'],
                ex_country: [],
                validators: [],
                denominations: [],
                ...normalized.updates,
            });
        } else {
            await WalletCatalog.updateOne({ _id: methodDoc._id }, { $set: normalized.updates });
            methodDoc = await WalletCatalog.findById(methodDoc._id).lean();
        }

        await clearWalletCaches();
        return res.json({ success: true, message: `${methodId} saved successfully`, method: methodDoc });
    } catch (err) {
        console.error('❌ Integration POST /wallet/method error:', err);
        return res.status(500).json({ success: false, message: 'Failed to save wallet method' });
    }
});

// 4. POST /wallet/method/delete — Delete a Wallet Method
router.post('/wallet/method/delete', integrationRateLimiter, validateApiKey('wallet_manage'), async (req, res) => {
    try {
        await connectMongo();
        const body = req.body || {};
        const selectedApp = String(body.selectedApp || body.appName || 'gamedost').trim();
        const methodId = String(body.methodId || '').trim();
        if (!methodId) return res.status(400).json({ success: false, message: 'methodId is required' });

        const delRes = await WalletCatalog.deleteOne({
            appName: { $regex: new RegExp(`^${selectedApp.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}$`, 'i') },
            methodId: { $regex: new RegExp(`^${methodId.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}$`, 'i') },
        });
        await clearWalletCaches();
        return res.json({ success: true, deletedCount: delRes.deletedCount || 0, message: `${methodId} deleted` });
    } catch (err) {
        console.error('❌ Integration POST /wallet/method/delete error:', err);
        return res.status(500).json({ success: false, message: 'Failed to delete wallet method' });
    }
});

// 5. POST /wallet/method/duplicate — Duplicate a Wallet Method
router.post('/wallet/method/duplicate', integrationRateLimiter, validateApiKey('wallet_manage'), async (req, res) => {
    try {
        await connectMongo();
        const body = req.body || {};
        const selectedApp = String(body.selectedApp || body.appName || 'gamedost').trim();
        const sourceMethodId = String(body.sourceMethodId || '').trim();
        const targetMethodId = String(body.targetMethodId || '').trim();
        if (!sourceMethodId || !targetMethodId) {
            return res.status(400).json({ success: false, message: 'sourceMethodId and targetMethodId are required' });
        }

        const sourceDoc = await WalletCatalog.findOne({
            appName: { $regex: new RegExp(`^${escapeRegex(selectedApp)}$`, 'i') },
            methodId: { $regex: new RegExp(`^${escapeRegex(sourceMethodId)}$`, 'i') },
        }).lean();
        if (!sourceDoc) return res.status(404).json({ success: false, message: 'Source method not found' });

        const exists = await WalletCatalog.findOne({
            appName: { $regex: new RegExp(`^${escapeRegex(selectedApp)}$`, 'i') },
            methodId: { $regex: new RegExp(`^${escapeRegex(targetMethodId)}$`, 'i') },
        }).lean();
        if (exists) return res.status(409).json({ success: false, message: `Target method ${targetMethodId} already exists` });

        const created = await WalletCatalog.create({
            ...sourceDoc,
            _id: undefined,
            appName: selectedApp,
            methodId: targetMethodId,
            title: `${sourceDoc.title || sourceMethodId} (Copy)`,
            denominations: (sourceDoc.denominations || []).map(d => ({
                denomId: `${targetMethodId}_${d.amount}`,
                amount: d.amount,
                coins: d.coins,
                enabled: d.enabled,
                subtitle: d.subtitle || '',
            })),
        });
        await clearWalletCaches();
        return res.json({ success: true, message: `${sourceMethodId} duplicated to ${targetMethodId}`, method: created });
    } catch (err) {
        console.error('❌ Integration POST /wallet/method/duplicate error:', err);
        return res.status(500).json({ success: false, message: 'Failed to duplicate wallet method' });
    }
});

// 6. POST /wallet/denomination — Add, Update, or Delete a Denomination
router.post('/wallet/denomination', integrationRateLimiter, validateApiKey('wallet_manage'), async (req, res) => {
    try {
        await connectMongo();
        const body = req.body || {};
        const selectedApp = String(body.selectedApp || body.appName || 'gamedost').trim();
        const methodId = String(body.methodId || '').trim();
        if (!methodId) return res.status(400).json({ success: false, message: 'methodId is required' });

        let methodDoc = await WalletCatalog.findOne({
            appName: { $regex: new RegExp(`^${selectedApp.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}$`, 'i') },
            methodId: { $regex: new RegExp(`^${methodId.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}$`, 'i') },
        });
        if (!methodDoc) {
            return res.status(404).json({ success: false, message: `Wallet method '${methodId}' not found for app '${selectedApp}'` });
        }

        const oldDenomId = String(body.oldDenominationId || body.oldId || '').trim();
        const isDelete = body.delete === true || body.action === 'delete';

        if (isDelete) {
            const targetId = oldDenomId || String(body.denominationId || body.denomId || '').trim();
            if (!targetId) return res.status(400).json({ success: false, message: 'denominationId or oldDenominationId required to delete' });
            methodDoc.denominations = (methodDoc.denominations || []).filter(d => d.denomId !== targetId);
            await methodDoc.save();
            await clearWalletCaches();
            return res.json({ success: true, message: 'Denomination deleted', denominations: methodDoc.denominations });
        }

        const amount = Number(body.amount);
        const coins = Number(body.coins);
        if (!Number.isFinite(amount) || amount <= 0) return res.status(400).json({ success: false, message: 'amount must be > 0' });
        if (!Number.isFinite(coins) || coins <= 0) return res.status(400).json({ success: false, message: 'coins must be > 0' });
        const enabled = parseWalletBool(body.enabled) ?? true;
        const subtitle = body.subtitle ? String(body.subtitle).trim() : '';

        const parsedAmount = Math.trunc(amount);
        const parsedCoins = Math.trunc(coins);
        const denomId = String(body.denominationId || body.denomId || `${methodDoc.methodId}_${parsedAmount}`).trim();

        const list = [...(methodDoc.denominations || [])].filter(d => d.denomId !== oldDenomId && d.denomId !== denomId);
        list.push({ denomId, amount: parsedAmount, coins: parsedCoins, enabled, subtitle });
        list.sort((a, b) => a.amount - b.amount);

        methodDoc.denominations = list;
        await methodDoc.save();
        await clearWalletCaches();

        return res.json({ success: true, message: 'Denomination saved', denomination: { denomId, amount: parsedAmount, coins: parsedCoins, enabled, subtitle }, denominations: methodDoc.denominations });
    } catch (err) {
        console.error('❌ Integration POST /wallet/denomination error:', err);
        return res.status(500).json({ success: false, message: 'Failed to save denomination' });
    }
});

// 7. POST /wallet/denominations/save-all — Bulk Save Denominations for a Method
router.post('/wallet/denominations/save-all', integrationRateLimiter, validateApiKey('wallet_manage'), async (req, res) => {
    try {
        await connectMongo();
        const body = req.body || {};
        const selectedApp = String(body.selectedApp || body.appName || 'gamedost').trim();
        const methodId = String(body.methodId || '').trim();
        const denominations = Array.isArray(body.denominations) ? body.denominations : null;
        if (!methodId || !denominations) {
            return res.status(400).json({ success: false, message: 'methodId and denominations array are required' });
        }

        const methodDoc = await WalletCatalog.findOne({
            appName: { $regex: new RegExp(`^${escapeRegex(selectedApp)}$`, 'i') },
            methodId: { $regex: new RegExp(`^${escapeRegex(methodId)}$`, 'i') },
        });
        if (!methodDoc) return res.status(404).json({ success: false, message: 'Wallet method not found' });
        const canonicalMethodId = methodDoc.methodId;

        const denomsMap = {};
        for (const d of (methodDoc.denominations || [])) {
            denomsMap[d.denomId] = d;
        }

        for (const item of denominations) {
            const amount = Number(item.amount);
            const coins = Number(item.coins);
            const enabled = parseWalletBool(item.enabled) ?? true;
            const oldId = String(item.oldDenominationId || '').trim();
            if (!Number.isFinite(amount) || amount <= 0 || !Number.isFinite(coins) || coins <= 0) {
                return res.status(400).json({ success: false, message: 'Each denomination must have amount > 0 and coins > 0' });
            }
            const parsedAmount = Math.trunc(amount);
            const parsedCoins = Math.trunc(coins);
            const denomId = `${canonicalMethodId}_${parsedAmount}`;
            if (oldId && oldId !== denomId) delete denomsMap[oldId];
            denomsMap[denomId] = { denomId, amount: parsedAmount, coins: parsedCoins, enabled, subtitle: item.subtitle ? String(item.subtitle).trim() : '' };
        }

        methodDoc.denominations = Object.values(denomsMap).sort((a, b) => a.amount - b.amount);
        await methodDoc.save();
        await clearWalletCaches();

        return res.json({ success: true, message: 'All denominations saved', denominations: methodDoc.denominations });
    } catch (err) {
        console.error('❌ Integration POST /wallet/denominations/save-all error:', err);
        return res.status(500).json({ success: false, message: 'Failed to save denominations' });
    }
});

module.exports = router;
