const express = require('express');
const router = express.Router();
const { DateTime } = require('luxon');
const connectMongo = require('../../admin/middlewares/connectMongo');
const adminAuth = require('../../admin/middlewares/adminAuth');
const User = require('../../admin/models/user');
const AppData = require('../../admin/models/appData');
const cacheService = require('../../services/cacheService');

const ALLOWED_PERMS = ['users', 'userActivity', 'appConfig', 'devMode', 'dashboard'];

function campaignPermCheck(req, res, next) {
    const isJson = req.xhr ||
        req.headers['x-requested-with'] === 'XMLHttpRequest' ||
        (req.headers.accept && req.headers.accept.includes('application/json')) ||
        req.path?.includes('/api/');
    if (!req.admin) {
        if (isJson) return res.status(401).json({ success: false, message: 'Unauthorized. Please login.' });
        return res.redirect('/login');
    }
    if (req.admin.role === 'superadmin') return next();
    const perms = req.admin.permissions || {};
    if (ALLOWED_PERMS.some(p => perms[p] === true)) return next();

    if (isJson) {
        return res.status(403).json({ success: false, message: 'Access denied: missing Campaign Users permission.' });
    }
    return res.status(403).send('Access Denied');
}

async function getConversionRate() {
    try {
        let appDataDoc = await cacheService.get('global:appData');
        if (!appDataDoc) {
            appDataDoc = await AppData.findOne({ key: 'appData' }).lean() || await AppData.findOne({}).lean();
        }
        const rate = Number(appDataDoc?.config?.conversionRate);
        return rate > 0 ? rate : 150;
    } catch (_) {
        return 150;
    }
}

function resolveIstDateBounds(range, startDateStr, endDateStr) {
    const zone = 'Asia/Kolkata';
    const now = DateTime.now().setZone(zone);
    const cleanRange = String(range || 'lifetime').trim().toLowerCase();

    if (cleanRange === 'lifetime' && !startDateStr && !endDateStr) {
        return { start: null, end: null };
    }
    if (cleanRange === 'today') {
        return { start: now.startOf('day').toJSDate(), end: now.endOf('day').toJSDate() };
    }
    if (cleanRange === 'yesterday') {
        const y = now.minus({ days: 1 });
        return { start: y.startOf('day').toJSDate(), end: y.endOf('day').toJSDate() };
    }
    if (cleanRange === '7d') {
        return { start: now.minus({ days: 6 }).startOf('day').toJSDate(), end: now.endOf('day').toJSDate() };
    }
    if (cleanRange === 'thismonth') {
        return { start: now.startOf('month').toJSDate(), end: now.endOf('day').toJSDate() };
    }
    if (cleanRange === 'lastmonth') {
        const lm = now.minus({ months: 1 });
        return { start: lm.startOf('month').toJSDate(), end: lm.endOf('month').toJSDate() };
    }

    let start = null;
    let end = null;
    if (startDateStr) {
        const s = DateTime.fromISO(String(startDateStr).trim(), { zone });
        if (s.isValid) start = s.startOf('day').toJSDate();
    }
    if (endDateStr) {
        const e = DateTime.fromISO(String(endDateStr).trim(), { zone });
        if (e.isValid) end = e.endOf('day').toJSDate();
    }
    return { start, end };
}

const GOOGLE_ADS_REGEX = /gclid|gbraid|wbraid|gad_source|gad_campaignid|utm_medium=cpc|googleads|googleadwords|adwords/i;
const ORGANIC_REF_REGEX = /utm_medium=organic|utm_source=google-play&utm_medium=organic|utm_medium=\(not%20set\)/i;

function parseReferrerParams(raw) {
    const str = String(raw || '').trim();
    const getParam = (key) => {
        const m = str.match(new RegExp(`(?:^|[?&\\s])${key}=([^&\\s]+)`, 'i'));
        if (!m || !m[1]) return '';
        try {
            return decodeURIComponent(m[1]);
        } catch (_) {
            return m[1];
        }
    };
    const isTrackMyUser = /tr_tranid/i.test(str);
    const isOrganic = !isTrackMyUser && !GOOGLE_ADS_REGEX.test(str) && ORGANIC_REF_REGEX.test(str);
    return {
        campaignType: isTrackMyUser ? 'trackmyuser' : (isOrganic ? 'organic' : 'google_ads'),
        trTranId: getParam('tr_tranid'),
        gadCampaignId: getParam('gad_campaignid'),
        gadSource: getParam('gad_source'),
        utmSource: getParam('utm_source'),
        utmMedium: getParam('utm_medium'),
        gclid: getParam('gclid'),
        gbraid: getParam('gbraid')
    };
}

// 1. RENDER CAMPAIGN USERS ADMIN PAGE
router.get('/campaign-users', adminAuth, campaignPermCheck, async (req, res) => {
    try {
        const admin = req.admin || {};
        const name = admin.name || 'Admin';
        const email = admin.email || '';
        const photo = String(name).split(' ').map(p => p[0] || '').join('').toUpperCase() || 'A';

        res.render('campaign-users/manage', {
            admin,
            name,
            email,
            photo,
            firebaseServices: req.firebaseServices || [],
            activePage: 'campaign-users'
        });
    } catch (err) {
        console.error('❌ Error rendering campaign-users page:', err);
        res.status(500).send('Internal Server Error');
    }
});

// 2. FETCH CAMPAIGN USERS LIST + KPI COUNTS + SORTING
router.get('/api/campaign-users/list', adminAuth, campaignPermCheck, async (req, res) => {
    try {
        await connectMongo();

        const source = String(req.query.source || 'all').trim().toLowerCase();
        const range = String(req.query.range || 'lifetime').trim().toLowerCase();
        const startDate = String(req.query.startDate || '').trim();
        const endDate = String(req.query.endDate || '').trim();
        const search = String(req.query.search || '').trim();
        const sortBy = String(req.query.sortBy || 'createdAt').trim();
        const sortOrder = String(req.query.sortOrder || 'desc').trim().toLowerCase() === 'asc' ? 1 : -1;
        const page = Math.max(1, parseInt(req.query.page, 10) || 1);
        const limit = Math.min(100, Math.max(10, parseInt(req.query.limit, 10) || 25));

        // Core classification rules:
        // 1) TrackMyUser: installReferrer contains tr_tranid
        // 2) Google Ads: installReferrer contains gclid / gbraid / wbraid / gad_source / gad_campaignid / cpc / googleads (or manual isGoogleAds with empty referrer), strictly excluding tr_tranid and organic
        // 3) Organic: installReferrer contains utm_medium=organic / utm_source=google-play&utm_medium=organic, excluding tr_tranid and Google Ads params
        const trackMyUserCond = {
            installReferrer: { $regex: /tr_tranid/i }
        };

        const googleAdsCond = {
            $and: [
                { installReferrer: { $not: /tr_tranid/i } },
                { installReferrer: { $not: ORGANIC_REF_REGEX } },
                {
                    $or: [
                        { installReferrer: { $regex: GOOGLE_ADS_REGEX } },
                        {
                            isGoogleAds: true,
                            $or: [
                                { installReferrer: { $exists: false } },
                                { installReferrer: '' },
                                { installReferrer: null }
                            ]
                        }
                    ]
                }
            ]
        };

        const organicCond = {
            $and: [
                { installReferrer: { $not: /tr_tranid/i } },
                { installReferrer: { $not: GOOGLE_ADS_REGEX } },
                { installReferrer: { $regex: ORGANIC_REF_REGEX } }
            ]
        };

        const paidCampaignCond = {
            $or: [trackMyUserCond, googleAdsCond]
        };

        const allCampaignCond = {
            $or: [trackMyUserCond, googleAdsCond, organicCond]
        };

        // Date bounds in IST
        const { start, end } = resolveIstDateBounds(range, startDate, endDate);
        const dateCond = {};
        if (start || end) {
            dateCond.createdAt = {};
            if (start) dateCond.createdAt.$gte = start;
            if (end) dateCond.createdAt.$lte = end;
        }

        // Today bounds in IST (always shown on KPI cards)
        const nowIst = DateTime.now().setZone('Asia/Kolkata');
        const todayStart = nowIst.startOf('day').toJSDate();
        const todayEnd = nowIst.endOf('day').toJSDate();
        const todayDateCond = { createdAt: { $gte: todayStart, $lte: todayEnd } };

        // Optional search condition
        let searchCond = null;
        if (search) {
            const escaped = search.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
            const rx = new RegExp(escaped, 'i');
            searchCond = {
                $or: [
                    { userId: rx },
                    { email: rx },
                    { displayName: rx },
                    { referralCode: rx },
                    { installReferrer: rx }
                ]
            };
        }

        const buildQuery = (baseSourceCond, extraDateCond = dateCond, includeSearch = false) => {
            const parts = [baseSourceCond];
            if (extraDateCond && Object.keys(extraDateCond).length > 0) parts.push(extraDateCond);
            if (includeSearch && searchCond) parts.push(searchCond);
            return parts.length === 1 ? parts[0] : { $and: parts };
        };

        let activeSourceCond = allCampaignCond;
        if (source === 'trackmyuser') activeSourceCond = trackMyUserCond;
        else if (source === 'google_ads') activeSourceCond = googleAdsCond;
        else if (source === 'organic') activeSourceCond = organicCond;
        else if (source === 'paid') activeSourceCond = paidCampaignCond;

        const listQuery = buildQuery(activeSourceCond, dateCond, true);

        const sortFieldMap = {
            coins: 'coins',
            totalCoins: 'totalCoins',
            gems: 'gems',
            name: 'displayName',
            joined: 'createdAt',
            createdAt: 'createdAt'
        };
        const sortField = sortFieldMap[sortBy] || 'createdAt';
        const sortObj = { [sortField]: sortOrder, _id: sortOrder };

        const offset = (page - 1) * limit;

        const [
            trackMyUserCount,
            googleAdsCount,
            organicCount,
            todayTrackMyUserCount,
            todayGoogleAdsCount,
            todayOrganicCount,
            filteredTotal,
            totalsAgg,
            users,
            conversionRate
        ] = await Promise.all([
            User.countDocuments(buildQuery(trackMyUserCond, dateCond, Boolean(searchCond))),
            User.countDocuments(buildQuery(googleAdsCond, dateCond, Boolean(searchCond))),
            User.countDocuments(buildQuery(organicCond, dateCond, Boolean(searchCond))),
            User.countDocuments(buildQuery(trackMyUserCond, todayDateCond, false)),
            User.countDocuments(buildQuery(googleAdsCond, todayDateCond, false)),
            User.countDocuments(buildQuery(organicCond, todayDateCond, false)),
            User.countDocuments(listQuery),
            User.aggregate([
                { $match: listQuery },
                {
                    $group: {
                        _id: null,
                        totalWalletCoins: { $sum: { $ifNull: ['$coins', 0] } },
                        totalEarnedCoins: { $sum: { $ifNull: ['$totalCoins', 0] } },
                        totalGems: { $sum: { $ifNull: ['$gems', 0] } }
                    }
                }
            ]),
            User.find(listQuery)
                .select('userId email displayName photoUrl coins totalCoins gems referralCode isGuest isBlocked isGoogleAds installReferrer acquisitionSource source createdAt firstLogin')
                .sort(sortObj)
                .skip(offset)
                .limit(limit)
                .lean(),
            getConversionRate()
        ]);

        const aggRow = totalsAgg[0] || { totalWalletCoins: 0, totalEarnedCoins: 0, totalGems: 0 };

        const formattedUsers = users.map(u => {
            const parsedRef = parseReferrerParams(u.installReferrer);
            return {
                userId: u.userId || '',
                name: u.displayName || (u.isGuest ? 'Guest User' : (u.email ? u.email.split('@')[0] : 'App User')),
                email: u.email || '',
                photoUrl: u.photoUrl || '',
                isGuest: Boolean(u.isGuest),
                blocked: Boolean(u.isBlocked),
                coins: Number(u.coins) || 0,
                totalCoins: Number(u.totalCoins) || 0,
                gems: Number(u.gems) || 0,
                referralCode: u.referralCode || '',
                installReferrer: u.installReferrer || '',
                campaignType: parsedRef.campaignType,
                trTranId: parsedRef.trTranId,
                gadCampaignId: parsedRef.gadCampaignId,
                gadSource: parsedRef.gadSource,
                utmSource: parsedRef.utmSource,
                utmMedium: parsedRef.utmMedium,
                joinedAt: u.createdAt || u.firstLogin || null
            };
        });

        return res.json({
            success: true,
            conversionRate,
            stats: {
                totalCampaignUsers: trackMyUserCount + googleAdsCount + organicCount,
                paidCampaignUsers: trackMyUserCount + googleAdsCount,
                trackMyUserCount,
                googleAdsCount,
                organicCount,
                todayTrackMyUserCount,
                todayGoogleAdsCount,
                todayOrganicCount,
                totalWalletCoins: aggRow.totalWalletCoins || 0,
                totalEarnedCoins: aggRow.totalEarnedCoins || 0,
                totalGems: aggRow.totalGems || 0
            },
            users: formattedUsers,
            total: filteredTotal,
            page,
            limit,
            totalPages: Math.max(1, Math.ceil(filteredTotal / limit))
        });
    } catch (err) {
        console.error('❌ Error fetching campaign users list:', err);
        return res.status(500).json({ success: false, message: 'Failed to load campaign users' });
    }
});

module.exports = router;

