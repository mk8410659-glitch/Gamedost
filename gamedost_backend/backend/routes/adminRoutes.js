const express = require('express');
const mongoose = require('mongoose');
const bcrypt = require('bcryptjs');
const cron = require('node-cron');
const jwt = require('jsonwebtoken');
const Admin = require('../admin/models/admin');
const AdminAuditLog = require('../admin/models/adminAuditLog');
const { adminAuditLogger } = require('../admin/middlewares/adminAuditLogger');
const adminAuth = require('../admin/middlewares/adminAuth');
const connectMongo = require('../admin/middlewares/connectMongo');
const { getOrInitFirebase } = require('../admin/middlewares/firebase-helper');
const DailyTask = require('../admin/models/dailyTask');
const PostbackLogs = require('../admin/models/postbackLogs');
const FirebaseService = require('../admin/models/firebaseService');
const dailyTask = require('../admin/models/dailyTask');
const PlayGames = require('../admin/models/playGames');
const ReadEarn = require('../admin/models/readEarn');
const cacheService = require('../services/cacheService');
const ReadEarnLogs = require('../admin/models/readEarnLogs');
const PayoutHistory = require('../admin/models/payoutHistory');
const PayoutRecord = require('../admin/models/payoutRecord');
const WalletCatalog = require('../admin/models/walletCatalog');
const RewardHistory = require('../admin/models/rewardHistory');
const { default: axios } = require('axios');
const { DateTime } = require('luxon');
const { FieldValue, AggregateField } = require('firebase-admin/firestore');
const { handlePayoutRoute, handlePayoutPostback } = require('../admin/middlewares/handle-payout');
const { sendNotificationViaApi } = require('../admin/middlewares/send-notification-api');
const BlockedHistory = require('../admin/models/blockedHistory');
const SuspiciousActivity = require('../admin/models/suspiciousActivity');
const DailyTaskCategory = require('../admin/models/dailyTaskCategory');
const DailyEarningSummary = require('../admin/models/dailyEarningSummary');
const { pushAutoConfig } = require('../services/autoConfigSyncService');
const ScreenshotProof = require('../admin/models/screenshotProof');
const DailyTaskProof = require('../admin/models/dailyTaskProof');
const Promoter = require('../admin/models/promoter');
const AppData = require('../admin/models/appData');
const OffersSettings = require('../admin/models/offersSettings');
const ReferralSettings = require('../admin/models/referralSettings');
const PromotionRequest = require('../admin/models/promotionRequest');
const SupportRequest = require('../admin/models/supportRequest');
const User = require('../admin/models/user');
const RewardRecord = require('../admin/models/rewardRecord');
const OfferwallRecord = require('../admin/models/offerwallRecord');
const Giveaway = require('../admin/models/giveaway');
const Leaderboard = require('../admin/models/leaderboard');
const SuperOfferHistory = require('../admin/models/superOfferHistory');
const snapshotService = require('../services/superOfferSnapshotService');
const BannerClickLogs = require('../admin/models/bannerClickLogs');
const crypto = require('crypto');
const { resolveOfferwallEnvFallbacks } = require('../services/offerwallEnvService');

// Helper to generate unique secret key
function generateSecretKey() {
    return crypto.randomBytes(16).toString('hex');
}

const router = express.Router();
router.use(adminAuditLogger);

const { adminRouter: trackMyUserAdminRouter } = require('./modules/trackMyUserRoutes');
router.use('/', trackMyUserAdminRouter);

const checkPermission = (...permissions) => {
    const permList = permissions.flat();
    return (req, res, next) => {
        const isJson = req.xhr || 
            req.headers['x-requested-with'] === 'XMLHttpRequest' ||
            req.headers['content-type'] === 'application/json' || 
            (req.headers.accept && req.headers.accept.includes('application/json')) ||
            req.originalUrl?.includes('/get-') ||
            req.path?.startsWith('/get-') ||
            req.path?.includes('/api/');
        if (!req.admin) {
            if (isJson) return res.status(401).json({ success: false, message: 'Unauthorized. Please login.' });
            return res.redirect('/login');
        }
        if (req.admin.role === 'superadmin') {
            return next();
        }
        if (req.admin.permissions) {
            const hasAnyPerm = permList.some(p => {
                if (req.admin.permissions[p] === true) return true;
                // Super Offer sub-permissions & master alias
                if (p === 'superOffer' && (
                    req.admin.permissions.superOffer === true ||
                    req.admin.permissions.superOfferConfig === true ||
                    req.admin.permissions.superOfferProofs === true ||
                    req.admin.permissions.superOfferCompleted === true ||
                    req.admin.permissions.superOfferHistory === true
                )) return true;
                if ((p === 'superOfferConfig' || p === 'superOfferProofs' || p === 'superOfferCompleted') && req.admin.permissions.superOffer === true) return true;
                if (p === 'superOfferHistory' && req.admin.permissions.superOffer === true) return true;
                // Daily Tasks sub-permissions & master alias
                if (p === 'dailyTasks' && (
                    req.admin.permissions.dailyTasks === true ||
                    req.admin.permissions.dailyTasksManage === true ||
                    req.admin.permissions.dailyTasksView === true
                )) return true;
                if (p === 'dailyTasksManage' && req.admin.permissions.dailyTasks === true) return true;
                if (p === 'dailyTasksView' && (req.admin.permissions.dailyTasks === true || req.admin.permissions.dailyTasksManage === true)) return true;
                return false;
            });
            if (hasAnyPerm) {
                return next();
            }
        }
        if (isJson) {
            return res.status(403).json({ success: false, message: `Access denied: missing '${permList.join(' or ')}' permission.` });
        }
        return res.status(403).send(`
            <html>
            <head>
                <title>Access Denied</title>
                <link rel="stylesheet" href="/css/admin.css">
            </head>
            <body style="display:flex; align-items:center; justify-content:center; height:100vh; background:#f8fafc; font-family:sans-serif; margin:0;">
                <div style="text-align:center; padding:40px; background:#fff; border:1px solid #e2e8f0; border-radius:16px; box-shadow:0 4px 12px rgba(15,23,42,0.03); max-width:400px;">
                    <div style="font-size:48px; margin-bottom:16px;">🚫</div>
                    <h2 style="margin:0 0 10px; color:#0f172a; font-size:20px; font-weight:700;">Access Denied</h2>
                    <p style="margin:0 0 20px; color:#64748b; font-size:14px; line-height:1.5;">You do not have permission to access the <strong>${permList.join(' / ')}</strong> section.</p>
                    <a href="/" class="btn-primary" style="display:inline-block; text-decoration:none; padding:10px 20px; border-radius:8px; font-size:14px; font-weight:600; color:#fff; background:#2563eb;">Back to Home</a>
                </div>
            </body>
            </html>
        `);
    };
};

const checkSuperAdmin = (req, res, next) => {
    if (!req.admin) {
        return res.redirect('/login');
    }
    if (req.admin.role === 'superadmin') {
        return next();
    }
    return res.status(403).send('Forbidden: Access is restricted to Super Admins only.');
};
const DASHBOARD_STATS_CACHE_TTL_MS = 60 * 1000;
const dashboardStatsCache = new Map();
const IST_TIMEZONE = 'Asia/Kolkata';
const APPDATA_DELAYED_KEYS = ['superOfferConfig'];
const APPDATA_INSTANT_SUB_KEYS = {};

function toIsoDate(value) {
    if (!value) return null;
    if (typeof value?.toDate === 'function') return value.toDate().toISOString();
    const date = value instanceof Date ? value : new Date(value);
    return Number.isNaN(date.getTime()) ? null : date.toISOString();
}

function getTodayBounds() {
    const zone = 'Asia/Kolkata';
    const start = DateTime.now().setZone(zone).startOf('day').toJSDate();
    const end = DateTime.now().setZone(zone).endOf('day').toJSDate();
    return { start, end };
}

function buildDailyBuckets(start, end, maxDays = 31) {
    if (!(start instanceof Date) || Number.isNaN(start.getTime())) return [];
    if (!(end instanceof Date) || Number.isNaN(end.getTime())) return [];
    if (end < start) return [];

    const dayMs = 24 * 60 * 60 * 1000;
    const totalDays = Math.floor((end.getTime() - start.getTime()) / dayMs) + 1;
    if (totalDays <= 0 || totalDays > maxDays) return [];

    const list = [];
    for (let i = 0; i < totalDays; i++) {
        const dayStart = new Date(start.getTime() + (i * dayMs));
        dayStart.setHours(0, 0, 0, 0);
        const dayEnd = new Date(dayStart);
        dayEnd.setHours(23, 59, 59, 999);

        list.push({
            start: dayStart,
            end: dayEnd,
            label: dayStart.toLocaleDateString('en-IN', { day: '2-digit', month: 'short' }),
        });
    }

    return list;
}

function getDashboardCache(cacheKey) {
    const cached = dashboardStatsCache.get(cacheKey);
    if (!cached) return null;
    if ((Date.now() - cached.ts) > DASHBOARD_STATS_CACHE_TTL_MS) {
        dashboardStatsCache.delete(cacheKey);
        return null;
    }
    return cached.payload;
}

function setDashboardCache(cacheKey, payload) {
    dashboardStatsCache.set(cacheKey, {
        ts: Date.now(),
        payload,
    });
}

function getNextIstMidnightUtcDate(fromDate = new Date()) {
    return DateTime
        .fromJSDate(fromDate, { zone: IST_TIMEZONE })
        .plus({ days: 1 })
        .startOf('day')
        .toUTC()
        .toJSDate();
}

function toDateOrNull(value) {
    if (!value) return null;
    if (value instanceof Date) return Number.isNaN(value.getTime()) ? null : value;
    if (typeof value?.toDate === 'function') {
        const date = value.toDate();
        return Number.isNaN(date.getTime()) ? null : date;
    }
    const parsed = new Date(value);
    return Number.isNaN(parsed.getTime()) ? null : parsed;
}

function stableStringify(value) {
    if (Array.isArray(value)) {
        return `[${value.map((item) => stableStringify(item)).join(',')}]`;
    }
    if (value && typeof value === 'object') {
        const keys = Object.keys(value).sort();
        return `{${keys.map((key) => `${JSON.stringify(key)}:${stableStringify(value[key])}`).join(',')}}`;
    }
    return JSON.stringify(value);
}

function areConfigsEqual(a, b) {
    return stableStringify(a) === stableStringify(b);
}

function normalizeRewardList(rewards) {
    if (!Array.isArray(rewards) || rewards.length === 0) {
        return { ok: false, message: 'Rewards must be a non-empty array' };
    }

    const normalized = [];
    for (let i = 0; i < rewards.length; i++) {
        const reward = rewards[i] || {};
        const productName = String(reward.productName || '').trim();
        const productImage = String(reward.productImage || '').trim();
        const productRank = Number(reward.productRank);
        const autoDistribute = reward.autoDistribute === true || reward.autoDistribute === 'true';
        const coins = reward.coins != null && reward.coins !== '' ? Number(reward.coins) : null;

        if (!productName || !productImage || !Number.isFinite(productRank) || productRank < 1) {
            return {
                ok: false,
                message: `Invalid reward at index ${i + 1}. productName, productImage and productRank(>=1) are required`
            };
        }

        if (coins !== null && (!Number.isFinite(coins) || coins < 0)) {
            return {
                ok: false,
                message: `Invalid coins at index ${i + 1}. coins must be a non-negative number`
            };
        }

        normalized.push({
            productName,
            productImage,
            productRank,
            autoDistribute,
            ...(coins !== null ? { coins } : {}),
        });
    }

    return { ok: true, data: normalized };
}

function pickFirebaseService(firebaseServices, appName) {
    if (appName) {
        return firebaseServices.find(service => service.appName === appName) || null;
    }
    return firebaseServices.find(service => service.prioritized) || firebaseServices[0] || null;
}

async function getAppConversionRate() {
    try {
        const cached = await cacheService.get('global:appData');
        const cachedRate = Number(cached?.appData?.conversionRate);
        if (Number.isFinite(cachedRate) && cachedRate > 0) {
            return cachedRate;
        }
        await connectMongo();
        const appDataDoc = await AppData.findOne({ key: 'appData' }).lean();
        const rate = Number(appDataDoc?.config?.conversionRate);
        if (Number.isFinite(rate) && rate > 0) {
            return rate;
        }
    } catch (e) {
        console.error('Error fetching conversionRate from appData:', e);
    }
    return 150;
}

function calculateHotOffersCoins({ payout, conversionRate = 150 }) {
    const payoutNum = Number(payout);
    const rateNum = Number(conversionRate);

    if (!Number.isFinite(payoutNum) || payoutNum <= 0) return 0;
    if (!Number.isFinite(rateNum) || rateNum <= 0) return 0;

    return Math.max(0, Math.floor(payoutNum * rateNum));
}

function normalizeBooleanInput(value) {
    if (typeof value === 'boolean') return value;
    if (value === 'true' || value === '1' || value === 1) return true;
    if (value === 'false' || value === '0' || value === 0) return false;
    return null;
}

async function resolveUserFromIdentifier({ email, userId }) {
    await connectMongo();
    const normalizedEmail = String(email || '').trim().toLowerCase();
    const normalizedUserId = String(userId || '').trim();

    if (normalizedUserId) {
        const user = await User.findOne({ userId: normalizedUserId }).lean();
        if (user) return { exists: true, data: () => user, id: user.userId };
    }

    if (normalizedEmail) {
        const user = await User.findOne({
            $or: [{ email: normalizedEmail }, { userId: normalizedEmail }]
        }).lean();
        if (user) return { exists: true, data: () => user, id: user.userId };
    }

    return null;
}

function normalizeStringArrayInput(value) {
    if (Array.isArray(value)) {
        return value.map((item) => String(item || '').trim()).filter(Boolean);
    }
    if (typeof value === 'string') {
        return value
            .split(',')
            .map((item) => item.trim())
            .filter(Boolean);
    }
    return [];
}

function normalizeWalletMethodUpdates(body = {}) {
    const updates = {};
    const has = (key) => Object.prototype.hasOwnProperty.call(body, key);

    if (has('enabled')) {
        const enabled = normalizeBooleanInput(body.enabled);
        if (enabled === null) return { ok: false, message: 'enabled must be boolean' };
        updates.enabled = enabled;
    }

    if (has('autoPayment')) {
        const autoPayment = normalizeBooleanInput(body.autoPayment);
        if (autoPayment === null) return { ok: false, message: 'autoPayment must be boolean' };
        updates.autoPayment = autoPayment;
    }

    if (has('instantThresholdEnabled')) {
        const instantThresholdEnabled = normalizeBooleanInput(body.instantThresholdEnabled);
        if (instantThresholdEnabled === null) return { ok: false, message: 'instantThresholdEnabled must be boolean' };
        updates.instantThresholdEnabled = instantThresholdEnabled;
    }

    if (has('instantThresholdLimit')) {
        const limit = Number(body.instantThresholdLimit);
        if (!Number.isFinite(limit) || limit < 0) return { ok: false, message: 'instantThresholdLimit must be a number >= 0' };
        updates.instantThresholdLimit = limit;
    }

    if (has('title')) {
        const title = String(body.title || '').trim();
        if (!title) return { ok: false, message: 'title cannot be empty' };
        updates.title = title;
    }

    if (has('image')) {
        updates.image = String(body.image || '').trim();
    }

    if (has('symbol')) {
        updates.symbol = String(body.symbol || '').trim();
    }

    if (has('rank')) {
        const rank = Number(body.rank);
        if (!Number.isFinite(rank) || rank < 0) return { ok: false, message: 'rank must be a number >= 0' };
        updates.rank = Math.trunc(rank);
    }

    if (has('country')) {
        const arr = normalizeStringArrayInput(body.country).map(c => String(c || '').trim().toUpperCase()).filter(Boolean);
        updates.country = arr.length > 0 ? arr : ['GLOBAL'];
    }

    if (has('ex_country')) {
        updates.ex_country = normalizeStringArrayInput(body.ex_country).map(c => String(c || '').trim().toUpperCase()).filter(Boolean);
    }

    if (has('validators')) {
        updates.validators = normalizeStringArrayInput(body.validators);
    }

    if (has('hints')) {
        if (typeof body.hints === 'object' && body.hints !== null) {
            const cleanHints = {};
            for (const [k, v] of Object.entries(body.hints)) {
                cleanHints[String(k).trim()] = String(v).trim();
            }
            updates.hints = cleanHints;
        } else if (typeof body.hints === 'string') {
            try {
                const parsed = JSON.parse(body.hints);
                if (typeof parsed === 'object' && parsed !== null) {
                    const cleanHints = {};
                    for (const [k, v] of Object.entries(parsed)) {
                        cleanHints[String(k).trim()] = String(v).trim();
                    }
                    updates.hints = cleanHints;
                }
            } catch (e) {
                // ignore
            }
        }
    }

    return { ok: true, updates };
}

function mapDenominationDoc(doc) {
    const data = doc.data() || {};
    return {
        id: doc.id,
        amount: Number(data.amount) || 0,
        coins: Number(data.coins) || 0,
        enabled: !!data.enabled,
    };
}

function isPlainObject(value) {
    return !!value && typeof value === 'object' && !Array.isArray(value);
}

function toNonNegativeNumber(value, fieldName) {
    const parsed = Number(value);
    if (!Number.isFinite(parsed) || parsed < 0) {
        return { ok: false, message: `${fieldName} must be a number >= 0` };
    }
    return { ok: true, value: parsed };
}

function hasObjectFields(value) {
    return isPlainObject(value) && Object.keys(value).length > 0;
}

function splitConfigByApplyMode(configKey, value) {
    if (!isPlainObject(value)) {
        return { immediate: null, delayed: null };
    }

    const immediateKeys = APPDATA_INSTANT_SUB_KEYS[configKey] || [];
    if (!immediateKeys.length) {
        return { immediate: null, delayed: value };
    }

    const immediate = {};
    const delayed = {};

    for (const [childKey, childValue] of Object.entries(value)) {
        if (immediateKeys.includes(childKey)) {
            immediate[childKey] = childValue;
        } else {
            delayed[childKey] = childValue;
        }
    }

    return {
        immediate: hasObjectFields(immediate) ? immediate : null,
        delayed: hasObjectFields(delayed) ? delayed : null,
    };
}

function sanitizePendingConfigValue(configKey, value) {
    return splitConfigByApplyMode(configKey, value).delayed;
}

function serializeFirestoreValue(value) {
    if (value instanceof Date) {
        return toIsoDate(value);
    }
    if (value && typeof value?.toDate === 'function') {
        return toIsoDate(value);
    }
    if (Array.isArray(value)) {
        return value.map(serializeFirestoreValue);
    }
    if (isPlainObject(value)) {
        const out = {};
        for (const [key, item] of Object.entries(value)) {
            out[key] = serializeFirestoreValue(item);
        }
        return out;
    }
    return value;
}

function normalizeAppDataPayload(payload = {}) {
    if (!isPlainObject(payload)) {
        return { ok: false, message: 'appData must be an object' };
    }

    const updates = {};
    const has = (key) => Object.prototype.hasOwnProperty.call(payload, key);

    if (has('conversionRate')) {
        const parsed = toNonNegativeNumber(payload.conversionRate, 'conversionRate');
        if (!parsed.ok) return parsed;
        updates.conversionRate = parsed.value > 0 ? Math.trunc(parsed.value) : 150;
    }

    if (has('showCoinConversionRate')) {
        updates.showCoinConversionRate = Boolean(payload.showCoinConversionRate === true || payload.showCoinConversionRate === 'true');
    }

    if (has('earningConfig')) {
        if (!isPlainObject(payload.earningConfig)) {
            return { ok: false, message: 'earningConfig must be an object' };
        }
        const earningConfig = {};
        const ec = payload.earningConfig;
        const hasEc = (key) => Object.prototype.hasOwnProperty.call(ec, key);

        if (hasEc('adEcpm')) {
            const parsed = toNonNegativeNumber(ec.adEcpm, 'earningConfig.adEcpm');
            if (!parsed.ok) return parsed;
            earningConfig.adEcpm = parsed.value;
        }

        if (hasEc('offerwallRate')) {
            const parsed = toNonNegativeNumber(ec.offerwallRate, 'earningConfig.offerwallRate');
            if (!parsed.ok) return parsed;
            earningConfig.offerwallRate = Math.trunc(parsed.value);
        }

        if (hasEc('readEarnEcpm')) {
            const parsed = toNonNegativeNumber(ec.readEarnEcpm, 'earningConfig.readEarnEcpm');
            if (!parsed.ok) return parsed;
            earningConfig.readEarnEcpm = parsed.value;
        }

        updates.earningConfig = earningConfig;
    }

    if (has('playtimeConfig')) {
        if (!isPlainObject(payload.playtimeConfig)) {
            return { ok: false, message: 'playtimeConfig must be an object' };
        }

        const playtimeConfig = {};
        const p = payload.playtimeConfig;
        const hasP = (key) => Object.prototype.hasOwnProperty.call(p, key);

        if (hasP('enabled')) {
            const enabled = normalizeBooleanInput(p.enabled);
            if (enabled === null) return { ok: false, message: 'playtimeConfig.enabled must be boolean' };
            playtimeConfig.enabled = enabled;
        }

        if (hasP('offerwallName')) {
            playtimeConfig.offerwallName = String(p.offerwallName || '').trim();
        }

        if (hasP('title')) {
            playtimeConfig.title = String(p.title || '').trim();
        }

        if (hasP('subtitle')) {
            playtimeConfig.subtitle = String(p.subtitle || '').trim();
        }

        updates.playtimeConfig = playtimeConfig;
    }

    if (has('followCoins')) {
        const parsed = toNonNegativeNumber(payload.followCoins, 'followCoins');
        if (!parsed.ok) return parsed;
        updates.followCoins = parsed.value;
    }

    if (has('dailyMaxPayout')) {
        const parsed = toNonNegativeNumber(payload.dailyMaxPayout, 'dailyMaxPayout');
        if (!parsed.ok) return parsed;
        updates.dailyMaxPayout = parsed.value;
    }

    if (has('signupBonusMode')) {
        const mode = String(payload.signupBonusMode || 'signup_direct').trim();
        updates.signupBonusMode = ['signup_direct', 'referral_code'].includes(mode) ? mode : 'signup_direct';
    }

    if (has('signupCoins')) {
        const parsed = toNonNegativeNumber(payload.signupCoins, 'signupCoins');
        if (!parsed.ok) return parsed;
        updates.signupCoins = parsed.value;
    }
    if (has('gameRewardedAds')) {
        const gameRewardedAds = normalizeBooleanInput(payload.gameRewardedAds);
        if (gameRewardedAds === null) return { ok: false, message: 'gameRewardedAds must be boolean' };
        updates.gameRewardedAds = gameRewardedAds;
    }

    if (has('shareText')) {
        updates.shareText = String(payload.shareText || '').trim();
    }

    if (has('adsConfig') || has('adsSettings')) {
        const rawAds = payload.adsConfig || payload.adsSettings;
        if (!isPlainObject(rawAds)) {
            return { ok: false, message: 'adsConfig must be an object' };
        }
        const adsConfig = {};
        const a = rawAds;
        const hasA = (key) => Object.prototype.hasOwnProperty.call(a, key);

        if (hasA('appId')) adsConfig.appId = String(a.appId || '').trim();
        if (hasA('appKey')) adsConfig.appKey = String(a.appKey || '').trim();
        if (hasA('splashKey')) adsConfig.splashKey = String(a.splashKey || '').trim();
        if (hasA('isSplashAdEnabled')) {
            const normSplash = normalizeBooleanInput(a.isSplashAdEnabled);
            adsConfig.isSplashAdEnabled = normSplash !== null ? normSplash : false;
        }
        if (hasA('interstitialKey')) adsConfig.interstitialKey = String(a.interstitialKey || '').trim();
        if (hasA('rewardedKey')) adsConfig.rewardedKey = String(a.rewardedKey || '').trim();
        if (hasA('nativeKey')) adsConfig.nativeKey = String(a.nativeKey || '').trim();
        if (hasA('bannerKey')) adsConfig.bannerKey = String(a.bannerKey || '').trim();

        // Master switch
        if (hasA('enabled') || hasA('isAdsEnabled')) {
            const enabledVal = hasA('enabled') ? a.enabled : a.isAdsEnabled;
            const enabled = normalizeBooleanInput(enabledVal);
            adsConfig.enabled = enabled !== null ? enabled : true;
            adsConfig.isAdsEnabled = adsConfig.enabled;
        }

        // Timing & Rate Limiting
        if (hasA('adCooldownSeconds')) {
            const cooldown = parseInt(a.adCooldownSeconds, 10);
            adsConfig.adCooldownSeconds = !isNaN(cooldown) && cooldown >= 0 ? cooldown : 60;
        }
        if (hasA('nativeAdRefreshCount')) {
            const refreshCount = parseInt(a.nativeAdRefreshCount, 10);
            adsConfig.nativeAdRefreshCount = !isNaN(refreshCount) && refreshCount >= 1 ? refreshCount : 4;
        }

        // Native Screen Toggles
        const nativeToggles = [
            'homeNativeEnabled',
            'walletNativeEnabled',
            'offerwallNativeEnabled',
            'playGamesNativeEnabled',
            'historyNativeEnabled',
            'battleArenaNativeEnabled',
            'superOfferNativeEnabled',
            'dailyChallengeNativeEnabled',
            'watchVideoNativeEnabled',
        ];
        for (const toggle of nativeToggles) {
            if (hasA(toggle)) {
                const norm = normalizeBooleanInput(a[toggle]);
                adsConfig[toggle] = norm !== null ? norm : false;
            }
        }

        // Fullscreen Action Placements ("none", "interstitial", "rewarded")
        const actionPlacements = [
            'redeemAdPlacement',
            'promoCodeAdPlacement',
            'watchEarnAdPlacement',
            'readEarnAdPlacement',
            'playGamesAdPlacement',
        ];
        for (const action of actionPlacements) {
            if (hasA(action)) {
                const val = String(a[action] || 'none').toLowerCase().trim();
                if (action === 'promoCodeAdPlacement') {
                    adsConfig[action] = ['interstitial', 'rewarded', '2x'].includes(val) ? val : 'none';
                    adsConfig.promoCode2xEnabled = (adsConfig[action] === '2x');
                } else {
                    adsConfig[action] = ['interstitial', 'rewarded'].includes(val) ? val : 'none';
                }
            }
        }

        // Promo Code 2X Rewarded Ad Bonus Switch (also synced if passed directly)
        if (hasA('promoCode2xEnabled') && adsConfig.promoCodeAdPlacement !== '2x') {
            const norm = normalizeBooleanInput(a.promoCode2xEnabled);
            adsConfig.promoCode2xEnabled = norm !== null ? norm : false;
            if (adsConfig.promoCode2xEnabled) {
                adsConfig.promoCodeAdPlacement = '2x';
            }
        }

        // Button-Click Counter Ad Settings (all toggles default OFF)
        if (hasA('buttonClickAdCount')) {
            const rawList = String(a.buttonClickAdCount || '')
                .split(',')
                .map(s => parseInt(s.trim(), 10))
                .filter(n => !isNaN(n) && n >= 1);
            adsConfig.buttonClickAdCount = rawList.length > 0 ? rawList.join(',') : '3';
        }
        if (hasA('buttonClickAdType')) {
            const adTypeVal = String(a.buttonClickAdType || 'interstitial').toLowerCase().trim();
            adsConfig.buttonClickAdType = ['interstitial', 'rewarded'].includes(adTypeVal) ? adTypeVal : 'interstitial';
        }
        const buttonClickToggles = [
            'superOfferCardClickAdEnabled',
            'arrowWaveCardClickAdEnabled',
            'diamondCatchCardClickAdEnabled',
            'dailyTaskCardClickAdEnabled',
            'promoCodeCardClickAdEnabled',
            'giveawayCardClickAdEnabled',
            'battlePandaCardClickAdEnabled',
            'playGamesCardClickAdEnabled',
            'watchVideoCardClickAdEnabled',
            'readArticleCardClickAdEnabled',
            'walletCardClickAdEnabled',
            'arrowWavePlayBtnClickAdEnabled',
            'diamondCatchPlayBtnClickAdEnabled',
        ];
        for (const toggle of buttonClickToggles) {
            if (hasA(toggle)) {
                const norm = normalizeBooleanInput(a[toggle]);
                adsConfig[toggle] = norm !== null ? norm : false;
            }
        }

        updates.adsConfig = adsConfig;
        updates.adsSettings = adsConfig;
    }

    if (has('payoutApiUrl')) {
        updates.payoutApiUrl = String(payload.payoutApiUrl || '').trim();
    }

    if (has('payoutApiToken')) {
        updates.payoutApiToken = String(payload.payoutApiToken || '').trim();
    }

    if (has('oneSignalAppId')) {
        updates.oneSignalAppId = String(payload.oneSignalAppId || '').trim();
    }

    if (has('oneSignalApiKey')) {
        updates.oneSignalApiKey = String(payload.oneSignalApiKey || '').trim();
    }

    if (has('streakCoins')) {
        const parsed = toNonNegativeNumber(payload.streakCoins, 'streakCoins');
        if (!parsed.ok) return parsed;
        updates.streakConfig = {
            ...(isPlainObject(updates.streakConfig) ? updates.streakConfig : {}),
            coins: Math.trunc(parsed.value),
        };
    }

    if (has('streakConfig')) {
        if (!isPlainObject(payload.streakConfig)) {
            return { ok: false, message: 'streakConfig must be an object' };
        }

        const streakConfig = isPlainObject(updates.streakConfig) ? updates.streakConfig : {};
        const s = payload.streakConfig;
        const hasS = (key) => Object.prototype.hasOwnProperty.call(s, key);

        if (hasS('coins')) {
            const parsed = toNonNegativeNumber(s.coins, 'streakConfig.coins');
            if (!parsed.ok) return parsed;
            streakConfig.coins = Math.trunc(parsed.value);
        }

        if (hasS('rewardedAds')) {
            const rewardedAds = normalizeBooleanInput(s.rewardedAds);
            if (rewardedAds === null) return { ok: false, message: 'streakConfig.rewardedAds must be boolean' };
            streakConfig.rewardedAds = rewardedAds;
        }

        updates.streakConfig = streakConfig;
    }

    if (has('maintenanceConfig')) {
        if (!isPlainObject(payload.maintenanceConfig)) {
            return { ok: false, message: 'maintenanceConfig must be an object' };
        }

        const maintenanceConfig = {};
        const m = payload.maintenanceConfig;
        const hasM = (key) => Object.prototype.hasOwnProperty.call(m, key);

        if (hasM('enabled')) {
            const enabled = normalizeBooleanInput(m.enabled);
            if (enabled === null) return { ok: false, message: 'maintenanceConfig.enabled must be boolean' };
            maintenanceConfig.enabled = enabled;
        }

        if (hasM('completedAt')) {
            if (m.completedAt === '' || m.completedAt === null) {
                maintenanceConfig.completedAt = null;
            } else {
                const date = new Date(m.completedAt);
                if (Number.isNaN(date.getTime())) {
                    return { ok: false, message: 'maintenanceConfig.completedAt must be a valid date' };
                }
                maintenanceConfig.completedAt = date;
            }
        }

        if (hasM('excludedUserIds')) {
            if (Array.isArray(m.excludedUserIds)) {
                maintenanceConfig.excludedUserIds = m.excludedUserIds
                    .map(x => String(x || '').trim())
                    .filter(Boolean);
            } else if (typeof m.excludedUserIds === 'string') {
                maintenanceConfig.excludedUserIds = m.excludedUserIds
                    .split(/[\n,]+/)
                    .map(x => x.trim())
                    .filter(Boolean);
            } else {
                maintenanceConfig.excludedUserIds = [];
            }
        }

        updates.maintenanceConfig = maintenanceConfig;
    }

    if (has('devCheckSkipUsers')) {
        if (Array.isArray(payload.devCheckSkipUsers)) {
            updates.devCheckSkipUsers = payload.devCheckSkipUsers
                .map(x => String(x || '').trim())
                .filter(Boolean);
        } else if (typeof payload.devCheckSkipUsers === 'string') {
            updates.devCheckSkipUsers = payload.devCheckSkipUsers
                .split(/[\n,]+/)
                .map(x => x.trim())
                .filter(Boolean);
        } else {
            updates.devCheckSkipUsers = [];
        }
    }





    if (has('superOfferConfig')) {
        if (!isPlainObject(payload.superOfferConfig)) {
            return { ok: false, message: 'superOfferConfig must be an object' };
        }

        const superOfferConfig = {};
        const s = payload.superOfferConfig;
        const hasS = (key) => Object.prototype.hasOwnProperty.call(s, key);

        if (hasS('reward')) {
            const parsed = toNonNegativeNumber(s.reward, 'superOfferConfig.reward');
            if (!parsed.ok) return parsed;
            superOfferConfig.reward = Math.trunc(parsed.value);
        }

        if (hasS('gemsRequired')) {
            const rawGems = String(s.gemsRequired !== undefined && s.gemsRequired !== null ? s.gemsRequired : '').trim();
            if (!rawGems) {
                superOfferConfig.gemsRequired = '20';
            } else if (/^\d+$/.test(rawGems)) {
                superOfferConfig.gemsRequired = rawGems;
            } else if (rawGems.includes(',')) {
                const parts = rawGems.split(',').map(p => p.trim()).filter(Boolean);
                const allNumbers = parts.length > 0 && parts.every(p => /^\d+$/.test(p));
                if (!allNumbers) {
                    return { ok: false, message: 'superOfferConfig.gemsRequired must be a number or comma-separated numbers (e.g. 26,28,29)' };
                }
                superOfferConfig.gemsRequired = parts.join(',');
            } else if (/^\d+\s*-\s*\d+$/.test(rawGems)) {
                superOfferConfig.gemsRequired = rawGems.replace(/\s+/g, '');
            } else {
                const parsed = toNonNegativeNumber(s.gemsRequired, 'superOfferConfig.gemsRequired');
                if (!parsed.ok) {
                    return { ok: false, message: 'superOfferConfig.gemsRequired must be a number or comma-separated numbers (e.g. 26,28,29)' };
                }
                superOfferConfig.gemsRequired = String(Math.trunc(parsed.value));
            }
        }

        if (hasS('hoursGap') || hasS('gapMinutes')) {
            const rawGap = String(s.gapMinutes || s.hoursGap || '60').trim();
            superOfferConfig.hoursGap = rawGap;
            superOfferConfig.gapMinutes = rawGap;
        }

        if (hasS('limitType')) {
            superOfferConfig.limitType = String(s.limitType || 'hours').trim();
        }

        if (hasS('dailyLimit')) {
            superOfferConfig.dailyLimit = String(s.dailyLimit || '10').trim();
        }

        if (hasS('superOfferDailyLimit')) {
            superOfferConfig.superOfferDailyLimit = String(s.superOfferDailyLimit || '10').trim();
        }

        if (hasS('gameDailyLimit')) {
            superOfferConfig.gameDailyLimit = String(s.gameDailyLimit || '10-20').trim();
        }

        if (hasS('dailyGemsForInstall')) {
            const parsed = toNonNegativeNumber(s.dailyGemsForInstall, 'superOfferConfig.dailyGemsForInstall');
            if (!parsed.ok) return parsed;
            superOfferConfig.dailyGemsForInstall = Math.trunc(parsed.value);
        }

        if (hasS('gameGems')) {
            const parsed = toNonNegativeNumber(s.gameGems, 'superOfferConfig.gameGems');
            if (!parsed.ok) return parsed;
            superOfferConfig.gameGems = Math.trunc(parsed.value);
        }

        if (hasS('installGems')) {
            const parsed = toNonNegativeNumber(s.installGems, 'superOfferConfig.installGems');
            if (!parsed.ok) return parsed;
            superOfferConfig.installGems = Math.trunc(parsed.value);
        }

        if (hasS('adsRequired')) {
            const adsRequired = normalizeBooleanInput(s.adsRequired);
            if (adsRequired === null) return { ok: false, message: 'superOfferConfig.adsRequired must be boolean' };
            superOfferConfig.adsRequired = adsRequired;
        }

        if (hasS('initialUsageSeconds')) {
            const parsed = toNonNegativeNumber(s.initialUsageSeconds, 'superOfferConfig.initialUsageSeconds');
            if (parsed.ok) superOfferConfig.initialUsageSeconds = Math.max(10, Math.trunc(parsed.value));
        }

        if (hasS('installTask')) {
            const installTask = normalizeBooleanInput(s.installTask);
            if (installTask === null) return { ok: false, message: 'superOfferConfig.installTask must be boolean' };
            superOfferConfig.installTask = installTask;
        }

        if (hasS('gameInstallTaskTriggerLimit')) {
            superOfferConfig.gameInstallTaskTriggerLimit = String(s.gameInstallTaskTriggerLimit || '10-20').trim();
        }

        if (hasS('adType')) {
            superOfferConfig.adType = String(s.adType || 'rewarded').trim().toLowerCase();
        }

        if (hasS('installTaskMb')) {
            const parsed = toNonNegativeNumber(s.installTaskMb, 'superOfferConfig.installTaskMb');
            if (!parsed.ok) return parsed;
            superOfferConfig.installTaskMb = Math.trunc(parsed.value);
        }

        if (hasS('gameInstallUsageSeconds')) {
            const parsed = toNonNegativeNumber(s.gameInstallUsageSeconds, 'superOfferConfig.gameInstallUsageSeconds');
            if (!parsed.ok) return parsed;
            superOfferConfig.gameInstallUsageSeconds = Math.trunc(parsed.value);
        }

        if (hasS('tutorialUrl')) {
            superOfferConfig.tutorialUrl = String(s.tutorialUrl || '').trim();
        }

        if (hasS('howToPlay')) {
            if (Array.isArray(s.howToPlay)) {
                superOfferConfig.howToPlay = s.howToPlay.map(item => String(item || '').trim()).filter(Boolean);
            } else if (typeof s.howToPlay === 'string') {
                superOfferConfig.howToPlay = s.howToPlay.split('\n').map(item => item.trim()).filter(Boolean);
            }
        }

        if (hasS('targetScores')) {
            if (Array.isArray(s.targetScores)) {
                superOfferConfig.targetScores = s.targetScores.map(item => parseInt(item)).filter(n => !isNaN(n) && n > 0);
            } else if (typeof s.targetScores === 'string') {
                superOfferConfig.targetScores = s.targetScores.split(',').map(item => parseInt(item.trim())).filter(n => !isNaN(n) && n > 0);
            }
            if (!superOfferConfig.targetScores || superOfferConfig.targetScores.length === 0) {
                superOfferConfig.targetScores = [10, 20, 30];
            }
        }
        if (hasS('superOfferVerificationEnabled')) {
            const superOfferVerificationEnabled = normalizeBooleanInput(s.superOfferVerificationEnabled);
            superOfferConfig.superOfferVerificationEnabled = superOfferVerificationEnabled !== null ? superOfferVerificationEnabled : true;
        }

        if (hasS('screenshotVerificationEnabled')) {
            const screenshotVerificationEnabled = normalizeBooleanInput(s.screenshotVerificationEnabled);
            superOfferConfig.screenshotVerificationEnabled = screenshotVerificationEnabled !== null ? screenshotVerificationEnabled : true;
        }

        if (hasS('activeMethod')) {
            const m = parseInt(s.activeMethod);
            if ([1, 2, 3, 4].includes(m)) {
                superOfferConfig.activeMethod = m;
                if (m === 1) {
                    superOfferConfig.installTask = false;
                    superOfferConfig.superOfferVerificationEnabled = false;
                    superOfferConfig.screenshotVerificationEnabled = false;
                } else if (m === 2) {
                    superOfferConfig.installTask = true;
                    superOfferConfig.superOfferVerificationEnabled = false;
                    superOfferConfig.screenshotVerificationEnabled = false;
                } else if (m === 3) {
                    superOfferConfig.installTask = true;
                    superOfferConfig.superOfferVerificationEnabled = true;
                    superOfferConfig.screenshotVerificationEnabled = false;
                } else if (m === 4) {
                    superOfferConfig.installTask = true;
                    superOfferConfig.superOfferVerificationEnabled = true;
                    superOfferConfig.screenshotVerificationEnabled = true;
                }
            }
        } else {
            // Infer activeMethod if not explicitly passed
            if (!superOfferConfig.superOfferVerificationEnabled && !superOfferConfig.installTask) {
                superOfferConfig.activeMethod = 1;
            } else if (!superOfferConfig.superOfferVerificationEnabled && superOfferConfig.installTask) {
                superOfferConfig.activeMethod = 2;
            } else if (superOfferConfig.superOfferVerificationEnabled && !superOfferConfig.screenshotVerificationEnabled) {
                superOfferConfig.activeMethod = 3;
            } else {
                superOfferConfig.activeMethod = 4;
            }
        }

        if (hasS('screenshotApprovalType')) {
            superOfferConfig.screenshotApprovalType = String(s.screenshotApprovalType || 'manual').trim();
        }

        if (hasS('screenshotAutoApproveDelay')) {
            superOfferConfig.screenshotAutoApproveDelay = String(s.screenshotAutoApproveDelay || '10-15').trim();
        }

        if (hasS('screenshotCoins')) {
            const parsed = toNonNegativeNumber(s.screenshotCoins, 'superOfferConfig.screenshotCoins');
            if (parsed.ok) superOfferConfig.screenshotCoins = Math.trunc(parsed.value);
        }

        if (hasS('removeCoinDeductionEnabled')) {
            const removeCoinDeductionEnabled = normalizeBooleanInput(s.removeCoinDeductionEnabled);
            superOfferConfig.removeCoinDeductionEnabled = removeCoinDeductionEnabled === true;
        }

        if (hasS('allowPermission')) {
            const allowPermission = normalizeBooleanInput(s.allowPermission);
            superOfferConfig.allowPermission = allowPermission !== null ? allowPermission : true;
            superOfferConfig.usagePermissionEnabled = superOfferConfig.allowPermission;
        } else if (hasS('usagePermissionEnabled')) {
            const usagePermissionEnabled = normalizeBooleanInput(s.usagePermissionEnabled);
            superOfferConfig.allowPermission = usagePermissionEnabled !== null ? usagePermissionEnabled : true;
            superOfferConfig.usagePermissionEnabled = superOfferConfig.allowPermission;
        }

        if (hasS('alreadyInstalledCheck')) {
            const alreadyInstalledCheck = normalizeBooleanInput(s.alreadyInstalledCheck);
            superOfferConfig.alreadyInstalledCheck = alreadyInstalledCheck === true;
        }

        function mapUsageStepsArray(arr) {
            if (!Array.isArray(arr)) return [];
            return arr.map((step, idx) => {
                const sec = parseInt(step.cooldownSeconds !== undefined ? step.cooldownSeconds : step.hoursGap) || 0;
                const usageSec = parseInt(step.usageSeconds !== undefined ? step.usageSeconds : (parseInt(step.minutes) ? parseInt(step.minutes) * 60 : 300)) || 300;
                const mins = usageSec >= 60 ? Math.round(usageSec / 60) : Math.ceil(usageSec / 60);
                return {
                    stepNumber: idx + 1,
                    name: String(step.name || `Use App Step ${idx + 1}`).trim(),
                    minutes: mins,
                    usageSeconds: usageSec,
                    coins: parseInt(step.coins) || 0,
                    cooldownSeconds: sec,
                    hoursGap: sec,
                };
            }).filter(st => (st.usageSeconds > 0 || st.minutes > 0) || st.coins > 0);
        }

        if (hasS('usageStepsM3')) {
            superOfferConfig.usageStepsM3 = mapUsageStepsArray(s.usageStepsM3);
        }

        if (hasS('usageStepsM4')) {
            superOfferConfig.usageStepsM4 = mapUsageStepsArray(s.usageStepsM4);
        }

        if (hasS('usageSteps')) {
            superOfferConfig.usageSteps = mapUsageStepsArray(s.usageSteps);
        }

        updates.superOfferConfig = superOfferConfig;
    }

    if (has('updateConfig')) {
        if (!isPlainObject(payload.updateConfig)) {
            return { ok: false, message: 'updateConfig must be an object' };
        }

        const updateConfig = {};
        const u = payload.updateConfig;
        const hasU = (key) => Object.prototype.hasOwnProperty.call(u, key);

        if (hasU('currentBuildNumber')) {
            const parsed = toNonNegativeNumber(u.currentBuildNumber, 'updateConfig.currentBuildNumber');
            if (!parsed.ok) return parsed;
            updateConfig.currentBuildNumber = Math.trunc(parsed.value);
        }

        if (hasU('currentVersion')) {
            updateConfig.currentVersion = String(u.currentVersion || '').trim();
        }

        if (hasU('message')) {
            updateConfig.message = String(u.message || '').trim();
        }

        if (hasU('updateUrl')) {
            updateConfig.updateUrl = String(u.updateUrl || '').trim();
        }

        updates.updateConfig = updateConfig;
    }

    if (has('urlConfig')) {
        if (!isPlainObject(payload.urlConfig)) {
            return { ok: false, message: 'urlConfig must be an object' };
        }

        const urlConfig = {};
        for (const [rawKey, rawValue] of Object.entries(payload.urlConfig)) {
            const key = String(rawKey || '').trim();
            if (!key) {
                return { ok: false, message: 'urlConfig keys cannot be empty' };
            }
            urlConfig[key] = rawValue === null || rawValue === undefined
                ? ''
                : String(rawValue).trim();
        }

        updates.urlConfig = urlConfig;
    }

    if (has('welcomePopup')) {
        if (!isPlainObject(payload.welcomePopup)) {
            return { ok: false, message: 'welcomePopup must be an object' };
        }

        const welcomePopup = {};
        const wp = payload.welcomePopup;
        const hasWp = (key) => Object.prototype.hasOwnProperty.call(wp, key);

        if (hasWp('enabled')) {
            const enabled = normalizeBooleanInput(wp.enabled);
            if (enabled === null) return { ok: false, message: 'welcomePopup.enabled must be boolean' };
            welcomePopup.enabled = enabled;
        }

        if (hasWp('imageUrl')) {
            welcomePopup.imageUrl = String(wp.imageUrl || '').trim();
        }

        if (hasWp('title')) {
            welcomePopup.title = String(wp.title || '').trim();
        }

        if (hasWp('message')) {
            welcomePopup.message = String(wp.message || '').trim();
        }

        if (hasWp('buttonName')) {
            welcomePopup.buttonName = String(wp.buttonName || '').trim();
        }

        if (hasWp('buttonClickUrl')) {
            welcomePopup.buttonClickUrl = String(wp.buttonClickUrl || '').trim();
        }

        if (hasWp('cap')) {
            const parsed = toNonNegativeNumber(wp.cap, 'welcomePopup.cap');
            if (!parsed.ok) return parsed;
            welcomePopup.cap = Math.trunc(parsed.value);
        }

        updates.welcomePopup = welcomePopup;
    }

    if (has('howToUseConfig')) {
        if (!isPlainObject(payload.howToUseConfig)) {
            return { ok: false, message: 'howToUseConfig must be an object' };
        }

        const howToUseConfig = {};
        const h = payload.howToUseConfig;

        const validKeys = [
            'dailyTask', 'dailyChallenge', 'battleArena', 'hotOffer', 'giveaway', 'offerwall', 'survey',
            'playGames', 'readEarn', 'watchEarn', 'playWin',
            'promoCode', 'referral', 'leaderboard', 'aToZ'
        ];

        for (const key of validKeys) {
            if (Object.prototype.hasOwnProperty.call(h, key)) {
                const item = h[key];
                if (isPlainObject(item)) {
                    const entry = {};
                    entry.enabled = normalizeBooleanInput(item.enabled) === true;
                    entry.title = String(item.title || '').trim();
                    entry.tutorialUrl = String(item.tutorialUrl || '').trim();

                    if (Array.isArray(item.steps)) {
                        entry.steps = item.steps.map(step => String(step || '').trim()).filter(Boolean);
                    } else if (typeof item.steps === 'string') {
                        entry.steps = item.steps.split('\n').map(step => step.trim()).filter(Boolean);
                    } else {
                        entry.steps = [];
                    }
                    howToUseConfig[key] = entry;
                }
            }
        }

        updates.howToUseConfig = howToUseConfig;
    }

    if (has('homeBanners')) {
        if (!Array.isArray(payload.homeBanners)) {
            return { ok: false, message: 'homeBanners must be an array' };
        }

        const homeBanners = [];
        for (const item of payload.homeBanners) {
            if (isPlainObject(item)) {
                homeBanners.push({
                    imageUrl: String(item.imageUrl || '').trim(),
                    clickUrl: String(item.clickUrl || '').trim(),
                    targetType: String(item.targetType || (item.isWebView ? 'webview' : (String(item.clickUrl || '').startsWith('app://') ? 'app' : 'web'))).trim(),
                    isWebView: item.isWebView === true || item.targetType === 'webview',
                    enabled: normalizeBooleanInput(item.enabled) !== false,
                });
            }
        }

        updates.homeBanners = homeBanners;
    }

    if (has('screenBanners')) {
        if (!isPlainObject(payload.screenBanners)) {
            return { ok: false, message: 'screenBanners must be an object' };
        }

        const screenBanners = {};
        for (const [screenKey, item] of Object.entries(payload.screenBanners)) {
            if (isPlainObject(item)) {
                screenBanners[screenKey] = {
                    imageUrl: String(item.imageUrl || '').trim(),
                    clickUrl: String(item.clickUrl || '').trim(),
                    enabled: normalizeBooleanInput(item.enabled) !== false,
                };
            }
        }

        updates.screenBanners = screenBanners;
    }

    return { ok: true, updates };
}

function normalizeOffersSettingsPayload(payload = {}) {
    if (!isPlainObject(payload)) {
        return { ok: false, message: 'offersSettings must be an object' };
    }

    const normalized = {};

    for (const [provider, raw] of Object.entries(payload)) {
        if (!isPlainObject(raw)) continue;

        const enabled = normalizeBooleanInput(raw.enabled);
        if (enabled === null) {
            return { ok: false, message: `${provider}.enabled must be boolean` };
        }

        const rank = Number(raw.rank);

        if (!Number.isFinite(rank) || rank < 0) {
            return { ok: false, message: `${provider}.rank must be number >= 0` };
        }

        const appId = String(raw.appId || '').trim();
        const secretKey = String(raw.secretKey || '').trim();
        const token = String(raw.token || '').trim();
        const appKey = String(raw.appKey || '').trim();
        const url = String(raw.url || '').trim();
        const customName = String(raw.customName || '').trim();
        const iconUrl = String(raw.iconUrl || '').trim();
        const category = String(raw.category || '').trim();

        normalized[provider] = {
            enabled,
            rank: Math.trunc(rank),
            appId,
            secretKey,
            token,
            appKey,
            url,
            customName,
            iconUrl,
            category,
        };
    }

    return { ok: true, offersSettings: normalized };
}

function normalizeReferralSettingsPayload(payload = {}) {
    if (!isPlainObject(payload)) {
        return { ok: false, message: 'referralSettings must be an object' };
    }

    const levels = ['firstLevel', 'secondLevel', 'thirdLevel'];
    const normalized = {};

    for (const level of levels) {
        const levelValue = payload[level];
        if (!isPlainObject(levelValue)) {
            normalized[level] = {};
            continue;
        }

        normalized[level] = {};
        for (const [category, value] of Object.entries(levelValue)) {
            const num = Number(value);
            if (!Number.isFinite(num) || num < 0) {
                return { ok: false, message: `${level}.${category} must be number >= 0` };
            }
            normalized[level][category] = num;
        }
    }

    // Referral Bonus, Levels Mode & Missions Normalization
    normalized.rewardMode = ['all', 'taskWise'].includes(payload.rewardMode) ? payload.rewardMode : 'all';
    normalized.allCommissionPercent = Number.isFinite(Number(payload.allCommissionPercent))
        ? Math.max(0, Math.min(100, Number(payload.allCommissionPercent)))
        : 10;
    normalized.referrerBonusCoins = Number.isFinite(Number(payload.referrerBonusCoins))
        ? Math.max(0, Math.round(Number(payload.referrerBonusCoins)))
        : 0;
    normalized.referrerBonusCondition = ['none', 'any_task', 'super_offer', 'daily_task', 'watch_earn', 'read_earn', 'play_games', 'offerwall'].includes(payload.referrerBonusCondition)
        ? payload.referrerBonusCondition
        : 'none';
    normalized.referredRewardEnabled = payload.referredRewardEnabled === true;
    normalized.referredRewardCoins = Number(payload.referredRewardCoins) >= 0 ? Number(payload.referredRewardCoins) : 0;
    normalized.missionsEnabled = payload.missionsEnabled === true;
    normalized.missionsSubtitle = typeof payload.missionsSubtitle === 'string'
        ? payload.missionsSubtitle.trim()
        : (typeof payload.missionsDescription === 'string' ? payload.missionsDescription.trim() : '');
    normalized.missions = [];
    if (Array.isArray(payload.missions)) {
        for (const m of payload.missions) {
            const target = Number(m.target);
            const reward = Number(m.reward);
            const enabled = m.enabled !== false;
            const title = String(m.title || `Invite ${target} Friends`).trim();
            const criteriaType = ['direct', 'withdrawal', 'offerwall', 'survey', 'super_offer'].includes(m.criteriaType)
                ? m.criteriaType
                : 'direct';
            const criteriaCount = Number(m.criteriaCount) > 0 ? Math.max(1, Math.round(Number(m.criteriaCount))) : 1;

            if (Number.isFinite(target) && target > 0 && Number.isFinite(reward) && reward >= 0) {
                normalized.missions.push({
                    id: String(m.id || `mission_${target}_${criteriaType}`),
                    target,
                    reward,
                    criteriaType,
                    criteriaCount: criteriaType === 'direct' ? 1 : criteriaCount,
                    enabled,
                    title
                });
            }
        }
        normalized.missions.sort((a, b) => a.target - b.target);
    }

    return { ok: true, referralSettings: normalized };
}

async function getFirestoreForApp(req, selectedApp) {
    const appName = String(selectedApp || '').trim();
    if (!appName) {
        return { ok: false, status: 400, message: 'App not selected' };
    }

    const selectedService =
        (Array.isArray(req.firebaseServices) ? req.firebaseServices : []).find(s => s.appName === appName)
        || await FirebaseService.findOne({ appName });

    const serviceAccount = selectedService?.serviceAccount;
    if (!serviceAccount) {
        return { ok: false, status: 404, message: 'Service account not found' };
    }

    try {
        const firebase = getOrInitFirebase(appName, serviceAccount);
        return {
            ok: true,
            appName,
            db: firebase.firestore(),
            firebase,
        };
    } catch (err) {
        console.warn('⚠️ Firestore API disabled/unavailable, using MongoDB mode:', err.message);
        return {
            ok: false,
            status: 500,
            message: 'Firestore API disabled, MongoDB mode active.',
        };
    }
}

// LOGIN
router.get('/login', (_, res) => {
    res.render('login');
});

router.post('/login', async (req, res) => {
    try {
        await connectMongo();
        const { email, password } = req.body;

        const admin = await Admin.findOne({ email });
        if (!admin) return res.json({
            success: false,
            message: 'Invalid email or password'
        });

        const match = await bcrypt.compare(password, admin.password);
        if (!match) return res.json({
            success: false,
            message: 'Invalid email or password'
        });

        const token = jwt.sign({ id: admin._id }, process.env.JWT_SECRET, { expiresIn: '30d' });
        res.cookie('adminToken', token, { httpOnly: true, maxAge: 30 * 24 * 60 * 60 * 1000 });
        res.json({
            success: true,
            message: 'Login successful',
            redirectUrl: '/'
        });
    } catch (err) {
        console.log(err);
        return res.json({
            success: false,
            message: 'Internal server error'
        });
    }
});

// ZODROID PANEL AUTO-LOGIN (SSO GATEWAY)
const usedSsoNonces = new Map();
router.get('/sso-login', async (req, res) => {
    try {
        const ssoSecret = (process.env.ZODROID_SSO_SECRET || 'd1a0c63790ae058ef1caaeda0445ccd890e99328f288e08b8051382c5afa2c14').trim();
        if (!ssoSecret) {
            return res.redirect('/login?sso_error=not_configured');
        }

        const rawToken = String(req.query.token || '').trim();
        const dotIdx = rawToken.indexOf('.');
        if (dotIdx <= 0) {
            return res.redirect('/login?sso_error=invalid_token');
        }

        const payloadB64 = rawToken.slice(0, dotIdx);
        const sigHex = rawToken.slice(dotIdx + 1);
        const expectedHex = crypto.createHmac('sha256', ssoSecret).update(payloadB64).digest('hex');

        const sigBuf = Buffer.from(sigHex, 'utf8');
        const expBuf = Buffer.from(expectedHex, 'utf8');
        if (sigBuf.length !== expBuf.length || !crypto.timingSafeEqual(sigBuf, expBuf)) {
            return res.redirect('/login?sso_error=bad_signature');
        }

        const payloadJson = Buffer.from(payloadB64.replace(/-/g, '+').replace(/_/g, '/'), 'base64').toString('utf8');
        const payload = JSON.parse(payloadJson);
        const nowSec = Math.floor(Date.now() / 1000);

        if (!payload || !payload.email || !payload.exp || Number(payload.exp) < nowSec) {
            return res.redirect('/login?sso_error=expired');
        }

        // Cleanup expired nonces & prevent replay
        for (const [k, expTs] of usedSsoNonces.entries()) {
            if (expTs < nowSec) usedSsoNonces.delete(k);
        }
        const nonce = String(payload.nonce || '');
        if (nonce) {
            if (usedSsoNonces.has(nonce)) {
                return res.redirect('/login?sso_error=reused');
            }
            usedSsoNonces.set(nonce, Number(payload.exp));
        }

        await connectMongo();
        const emailClean = String(payload.email).trim();
        const admin = await Admin.findOne({ email: new RegExp('^' + emailClean.replace(/[.*+?^${}()|[\]\\]/g, '\\$&') + '$', 'i') });
        if (!admin) {
            return res.redirect('/login?sso_error=admin_not_found');
        }

        const token = jwt.sign({ id: admin._id }, process.env.JWT_SECRET, { expiresIn: '30d' });
        res.cookie('adminToken', token, { httpOnly: true, maxAge: 30 * 24 * 60 * 60 * 1000 });
        return res.redirect('/');
    } catch (err) {
        console.error('[SSO Login Error]:', err.message);
        return res.redirect('/login?sso_error=server_error');
    }
});

// DASHBOARD
router.get('/', adminAuth, (req, res) => {
    const { name, email } = req.admin;
    const firebaseServices = req.firebaseServices;

    const activeApp = firebaseServices.find(app => app.prioritized) || firebaseServices[0];

    if (activeApp?.appName && activeApp?.serviceAccount) {
        getOrInitFirebase(activeApp.appName, activeApp.serviceAccount);
    }

    res.render('dashboard', {
        name,
        email,
        photo: name.split(' ').map(part => part[0]).join('').toUpperCase(),
        firebaseServices,
    });
});

// LOGOUT
router.get('/logout', (_, res) => {
    res.clearCookie('adminToken');
    res.redirect('/login');
});

// ADMIN MANAGER LIST
router.get('/admin-manager', adminAuth, checkSuperAdmin, async (req, res) => {
    try {
        await connectMongo();
        const admins = await Admin.find({}).sort({ createdAt: -1 });
        const { name, email } = req.admin;
        res.render('admin-manager', {
            name,
            email,
            photo: name.split(' ').map(part => part[0]).join('').toUpperCase(),
            firebaseServices: req.firebaseServices,
            admins
        });
    } catch (err) {
        console.error('Error rendering admin manager:', err);
        res.status(500).send('Internal Server Error');
    }
});

// ADD ADMIN
router.post('/admin-manager/add', adminAuth, checkSuperAdmin, async (req, res) => {
    try {
        await connectMongo();
        const { name, email, password, role, permissions } = req.body;

        if (!name || !email || !password) {
            return res.json({ success: false, message: 'All fields are required.' });
        }
        if (password.length < 6) {
            return res.json({ success: false, message: 'Password must be at least 6 characters.' });
        }

        const existing = await Admin.findOne({ email });
        if (existing) {
            return res.json({ success: false, message: 'Admin with this email already exists.' });
        }

        const hashedPassword = await bcrypt.hash(password, 10);

        const newAdmin = new Admin({
            name,
            email,
            password: hashedPassword,
            role,
            permissions: role === 'superadmin' ? {} : permissions
        });

        await newAdmin.save();
        res.json({ success: true, message: 'Admin added successfully.' });
    } catch (err) {
        console.error('Error adding admin:', err);
        res.json({ success: false, message: 'Internal server error.' });
    }
});

// EDIT ADMIN
router.post('/admin-manager/edit/:id', adminAuth, checkSuperAdmin, async (req, res) => {
    try {
        await connectMongo();
        const { name, password, role, permissions } = req.body;
        const adminId = req.params.id;

        const admin = await Admin.findById(adminId);
        if (!admin) {
            return res.json({ success: false, message: 'Admin not found.' });
        }

        admin.name = name;
        admin.role = role;
        admin.permissions = role === 'superadmin' ? {} : permissions;

        if (password) {
            if (password.length < 6) {
                return res.json({ success: false, message: 'Password must be at least 6 characters.' });
            }
            admin.password = await bcrypt.hash(password, 10);
        }

        await admin.save();
        res.json({ success: true, message: 'Admin updated successfully.' });
    } catch (err) {
        console.error('Error editing admin:', err);
        res.json({ success: false, message: 'Internal server error.' });
    }
});

// DELETE ADMIN
router.post('/admin-manager/delete/:id', adminAuth, checkSuperAdmin, async (req, res) => {
    try {
        await connectMongo();
        const adminId = req.params.id;

        // Prevent self deletion
        if (String(adminId) === String(req.admin._id)) {
            return res.json({ success: false, message: 'You cannot delete yourself.' });
        }

        const deleted = await Admin.findByIdAndDelete(adminId);
        if (!deleted) {
            return res.json({ success: false, message: 'Admin not found.' });
        }

        res.json({ success: true, message: 'Admin deleted successfully.' });
    } catch (err) {
        console.error('Error deleting admin:', err);
        res.json({ success: false, message: 'Internal server error.' });
    }
});

// ADMIN AUDIT LOGS PAGE & API
router.get('/admin-audit-logs', adminAuth, checkSuperAdmin, async (req, res) => {
    try {
        await connectMongo();
        const { name, email } = req.admin;
        return res.render('audit-logs', {
            name,
            email,
            photo: name.split(' ').map(part => part[0]).join('').toUpperCase(),
            firebaseServices: req.firebaseServices,
        });
    } catch (err) {
        console.error('Error rendering audit logs page:', err);
        return res.status(500).send('Internal Server Error');
    }
});

router.get('/admin-manager/audit-logs', adminAuth, checkSuperAdmin, async (req, res) => {
    try {
        await connectMongo();
        const page = Math.max(1, parseInt(req.query.page, 10) || 1);
        const limit = Math.min(100, Math.max(10, parseInt(req.query.limit, 10) || 25));
        const search = String(req.query.search || '').trim();

        const query = {};
        if (search) {
            const escaped = search.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
            const rx = new RegExp(escaped, 'i');
            query.$or = [
                { adminName: rx },
                { adminEmail: rx },
                { action: rx },
                { path: rx },
            ];
        }

        const [total, logs] = await Promise.all([
            AdminAuditLog.countDocuments(query),
            AdminAuditLog.find(query)
                .sort({ createdAt: -1 })
                .skip((page - 1) * limit)
                .limit(limit)
                .lean(),
        ]);

        return res.json({
            success: true,
            logs,
            total,
            page,
            totalPages: Math.max(1, Math.ceil(total / limit)),
        });
    } catch (err) {
        console.error('Error fetching admin audit logs:', err);
        return res.status(500).json({ success: false, message: 'Failed to load audit logs.' });
    }
});

router.post('/admin-manager/audit-logs/clear', adminAuth, checkSuperAdmin, async (req, res) => {
    try {
        await connectMongo();
        const result = await AdminAuditLog.deleteMany({});
        return res.json({
            success: true,
            deletedCount: result.deletedCount || 0,
            message: 'Audit logs cleared successfully.',
        });
    } catch (err) {
        console.error('Error clearing audit logs:', err);
        return res.status(500).json({ success: false, message: 'Failed to clear audit logs.' });
    }
});

// USER ACTIVITY PAGE
router.get('/user-activity', adminAuth, checkPermission('userActivity'), async (req, res) => {
    const { name, email } = req.admin;
    const firebaseServices = req.firebaseServices;

    res.render('user-activity', {
        name,
        email,
        photo: name.split(' ').map(part => part[0]).join('').toUpperCase(),
        firebaseServices,
    });
});

// UNUSUAL ACTIVITY PAGE
router.get('/unusual-activity', adminAuth, checkPermission('unusualActivity'), async (req, res) => {
    const { name, email } = req.admin;
    const firebaseServices = req.firebaseServices;

    res.render('unusual-activity', {
        name,
        email,
        photo: name.split(' ').map(part => part[0]).join('').toUpperCase(),
    });
});

const { getRedisStatus, flushRedisCache, deleteRedisKey } = require('../admin/middlewares/antiReplayMiddleware');
const RedisConfig = require('../admin/models/redisConfig');

// REDIS MANAGEMENT PAGE
router.get(['/redis-manage', '/admin/redis-manage'], adminAuth, async (req, res) => {
    const { name, email } = req.admin;
    await connectMongo();
    let redisConfig = await RedisConfig.findOne({ key: 'redisConfig' }).lean();
    if (!redisConfig) {
        redisConfig = {
            isEnabled: cacheService.isRedisActive(),
            globalTtlSeconds: cacheService.getTtl('global'),
            leaderboardTtlSeconds: cacheService.getTtl('leaderboard')
        };
    }
    const status = await getRedisStatus();
    res.render('redis-manage', {
        name,
        email,
        admin: req.admin,
        photo: name.split(' ').map(part => part[0]).join('').toUpperCase(),
        redisConfig,
        isRedisActive: cacheService.isRedisActive(),
        initialKeys: status.keys || [],
        initialKeysCount: status.keysCount || 0
    });
});

// REDIS STATUS API
router.get(['/api/admin/redis-status', '/redis-status', '/admin/redis-status'], adminAuth, async (req, res) => {
    try {
        const status = await getRedisStatus();
        res.json({ success: true, ...status });
    } catch (e) {
        res.status(500).json({ success: false, message: e.message });
    }
});

// REDIS KEY VALUE INSPECTOR API
router.get(['/api/admin/redis-key-value', '/redis-key-value', '/admin/redis-key-value'], adminAuth, async (req, res) => {
    try {
        const key = req.query?.key;
        if (!key) {
            return res.status(400).json({ success: false, message: 'Missing key parameter' });
        }

        const redisClient = cacheService.getClient();
        if (!redisClient) {
            return res.json({
                success: true,
                key,
                type: 'MEMORY',
                ttl: -1,
                value: 'In-Memory fallback active. Value not directly readable.'
            });
        }

        const [type, ttl] = await Promise.all([
            redisClient.type(key).catch(() => 'string'),
            redisClient.ttl(key).catch(() => -1)
        ]);

        let rawVal = null;
        if (type === 'string') {
            rawVal = await redisClient.get(key);
        } else if (type === 'zset') {
            rawVal = await redisClient.zrevrange(key, 0, 99, 'WITHSCORES');
        } else if (type === 'hash') {
            rawVal = await redisClient.hgetall(key);
        } else if (type === 'set') {
            rawVal = await redisClient.smembers(key);
        } else if (type === 'list') {
            rawVal = await redisClient.lrange(key, 0, 99);
        } else {
            rawVal = await redisClient.get(key).catch(() => '');
        }

        return res.json({
            success: true,
            key,
            type: (type || 'string').toUpperCase(),
            ttl: ttl !== undefined ? Number(ttl) : -1,
            value: rawVal
        });
    } catch (e) {
        console.error('❌ Error inspecting Redis key:', e);
        return res.status(500).json({ success: false, message: e.message });
    }
});

// REDIS TOGGLE API (ON/OFF Switch)
router.post(['/api/admin/redis-toggle', '/redis-toggle', '/admin/redis-toggle'], adminAuth, async (req, res) => {
    try {
        const fs = require('fs');
        const path = require('path');
        const { enabled } = req.body;
        const isEnabled = enabled === true || enabled === 'true' || enabled === 1;

        // Toggle in runtime cacheService
        cacheService.toggleRedis(isEnabled);

        // Persist in Mongo
        await connectMongo();
        const configDoc = await RedisConfig.findOneAndUpdate(
            { key: 'redisConfig' },
            { $set: { isEnabled, updatedAt: new Date() } },
            { new: true, upsert: true }
        );

        // Persist in .env file
        try {
            const envPath = path.resolve(__dirname, '../../.env');
            if (fs.existsSync(envPath)) {
                let envContent = fs.readFileSync(envPath, 'utf8');
                if (envContent.includes('REDIS_ENABLED=')) {
                    envContent = envContent.replace(/REDIS_ENABLED=.*/g, `REDIS_ENABLED=${isEnabled ? 'true' : 'false'}`);
                } else {
                    envContent += `\nREDIS_ENABLED=${isEnabled ? 'true' : 'false'}\n`;
                }
                fs.writeFileSync(envPath, envContent, 'utf8');
            }
        } catch (envErr) {
            console.warn('⚠️ Could not update .env file:', envErr.message);
        }

        const status = await getRedisStatus();

        res.json({
            success: true,
            message: isEnabled ? 'Redis enabled successfully!' : 'Redis disabled (switched to In-Memory fallback)',
            isRedisActive: cacheService.isRedisActive(),
            config: cacheService.getConfig(),
            keysCount: status.keysCount || 0,
            keys: status.keys || []
        });
    } catch (e) {
        res.status(500).json({ success: false, message: e.message });
    }
});

// REDIS CONFIG UPDATE API (TTL & Settings)
router.post(['/api/admin/redis-config', '/redis-config', '/admin/redis-config'], adminAuth, async (req, res) => {
    try {
        const {
            isEnabled,
            globalTtlSeconds,
            leaderboardTtlSeconds
        } = req.body;

        await connectMongo();
        const updateData = { updatedAt: new Date() };

        if (typeof isEnabled !== 'undefined') {
            updateData.isEnabled = isEnabled === true || isEnabled === 'true';
            cacheService.toggleRedis(updateData.isEnabled);
        }
        if (typeof globalTtlSeconds !== 'undefined') {
            updateData.globalTtlSeconds = Math.max(5, parseInt(globalTtlSeconds, 10) || 300);
        }
        if (typeof leaderboardTtlSeconds !== 'undefined') {
            updateData.leaderboardTtlSeconds = Math.max(5, parseInt(leaderboardTtlSeconds, 10) || 60);
        }

        const configDoc = await RedisConfig.findOneAndUpdate(
            { key: 'redisConfig' },
            { $set: updateData },
            { new: true, upsert: true }
        );

        cacheService.updateConfig(configDoc.toObject ? configDoc.toObject() : configDoc);
        const status = await getRedisStatus();

        res.json({
            success: true,
            message: 'Redis TTL settings updated successfully!',
            config: cacheService.getConfig(),
            keysCount: status.keysCount || 0,
            keys: status.keys || []
        });
    } catch (e) {
        res.status(500).json({ success: false, message: e.message });
    }
});

// REDIS FLUSH/RESET API
router.post(['/api/admin/redis-flush', '/redis-flush', '/admin/redis-flush'], adminAuth, async (req, res) => {
    try {
        await flushRedisCache();
        res.json({ success: true, message: 'Game Dost Redis & RAM cache reset successfully' });
    } catch (e) {
        res.status(500).json({ success: false, message: e.message });
    }
});

// REDIS DELETE SINGLE KEY API
router.post(['/api/admin/redis-delete-key', '/redis-delete-key', '/admin/redis-delete-key'], adminAuth, async (req, res) => {
    try {
        const { key } = req.body;
        if (key) {
            await deleteRedisKey(key);
        }
        res.json({ success: true, message: 'Key deleted' });
    } catch (e) {
        res.status(500).json({ success: false, message: e.message });
    }
});

// CONFIRM PAYMENTS PAGE
router.get('/confirm-payments', adminAuth, checkPermission('payouts'), (req, res) => {
    const { name, email } = req.admin;
    const firebaseServices = req.firebaseServices;

    res.render('payout/manage', {
        name,
        email,
        photo: name.split(' ').map(part => part[0]).join('').toUpperCase(),
        firebaseServices,
    });
});

// PENDING PAYOUT REQUESTS
router.post('/pending-payout-requests', adminAuth, checkPermission('payouts'), async (req, res) => {
    try {
        const selectedApp = String(req.body?.selectedApp || '').trim();
        const dbState = await getFirestoreForApp(req, selectedApp);

        if (!dbState.ok) {
            return res.status(dbState.status).json({
                success: false,
                message: dbState.message,
            });
        }

        await connectMongo();
        const records = await PayoutRecord.find({
            status: { $in: ['pending', 'inprogress', 'in_progress'] }
        }).sort({ timestamp: 1, createdAt: 1 }).lean();

        const uniqueUserIds = Array.from(new Set(records.map(r => String(r.userId || '').trim()).filter(Boolean)));
        const userCountryMap = {};
        if (uniqueUserIds.length > 0) {
            const users = await User.find(
                { userId: { $in: uniqueUserIds } },
                { userId: 1, country: 1 }
            ).lean();
            for (const u of users) {
                if (u.userId && u.country) {
                    userCountryMap[String(u.userId).trim()] = String(u.country).trim().toUpperCase();
                }
            }
        }

        const requests = records.map((data) => {
            const methodName = String(data.methodName || '').trim();
            const methodPayload = data.methodDetails || {};
            const uid = String(data.userId || '').trim();
            const userCountry = userCountryMap[uid] || '';
            const rawReqCountry = String(
                data.country ||
                (typeof methodPayload === 'object' && methodPayload !== null ? methodPayload.country : '') ||
                userCountry ||
                ''
            ).trim().toUpperCase();
            const cleanCountry = (!rawReqCountry || rawReqCountry === 'UNKNOWN' || rawReqCountry === 'NULL' || rawReqCountry === 'UNDEFINED')
                ? ''
                : (rawReqCountry === 'INDIA' || rawReqCountry === 'IND' ? 'IN' : rawReqCountry);

            return {
                id: data.orderId,
                status: String(data.status || ''),
                orderId: String(data.orderId || ''),
                txnId: String(data.txnId || ''),
                userId: uid,
                email: String(data.email || ''),
                country: cleanCountry,
                userCountry,
                symbol: String(data.symbol || '₹'),
                methodName,
                amount: Number(data.amount ?? 0) || 0,
                coins: Number(data.coins ?? 0) || 0,
                methodData: methodPayload,
                timestamp: toIsoDate(data.timestamp || data.createdAt),
                processTimestamp: toIsoDate(data.processTimestamp),
            };
        }).sort((a, b) => {
            const ta = a.timestamp ? new Date(a.timestamp).getTime() : 0;
            const tb = b.timestamp ? new Date(b.timestamp).getTime() : 0;
            return ta - tb;
        });

        return res.json({
            success: true,
            app: dbState.appName,
            count: requests.length,
            requests,
        });
    } catch (err) {
        console.error('❌ Pending payout fetch error:', err);
        return res.status(500).json({
            success: false,
            message: 'Failed to fetch pending payout requests',
        });
    }
});

// APPXO PAYOUT POSTBACK
router.post('/payout-postback', async (req, res) => {
    try {
        await connectMongo();

        const firebaseServices = await FirebaseService.find(
            {},
            { _id: 0, appName: 1, serviceAccount: 1 },
        );

        return handlePayoutPostback(req, res, {
            firebaseServices,
            FieldValue,
        });
    } catch (err) {
        console.error('❌ Payout postback error:', err);
        return res.status(500).json({
            success: false,
            message: 'Failed to process payout postback',
        });
    }
});

// HANDLE PAYOUT ACTIONS (REJECT ACTIVE, PROCEED PENDING)
router.post('/handle-payout', adminAuth, checkPermission('payouts'), async (req, res) => {
    try {
        const requestedUserId = String(req.body?.userId || '').trim();
        const orderId = String(req.body?.orderId || '').trim();
        const action = String(req.body?.action || '').trim().toLowerCase();
        const app = String(req.body?.app || req.body?.selectedApp || '').trim();

        if (!orderId || !app || !['proceed', 'reject', 'mark_success', 'success', 'delete'].includes(action)) {
            return res.status(400).json({
                success: false,
                message: 'Invalid parameters',
            });
        }

        const dbState = await getFirestoreForApp(req, app);
        if (!dbState.ok) {
            return res.status(dbState.status).json({
                success: false,
                message: dbState.message,
            });
        }

        const db = dbState.db;
        const now = new Date();

        await connectMongo();
        const payoutData = await PayoutRecord.findOne({ orderId }).lean();

        if (!payoutData) {
            return res.status(404).json({
                success: false,
                message: 'Payout record not found',
            });
        }

        if (action === 'delete') {
            await PayoutRecord.deleteOne({ orderId });
            try {
                await PayoutHistory.deleteOne({ orderId });
            } catch (delErr) {
                console.warn('⚠️ Could not delete PayoutHistory:', delErr?.message);
            }
            return res.json({
                success: true,
                status: 'deleted',
                message: 'Payout request deleted successfully.',
            });
        }

        // 🛡️ Atomic Status Lock to completely prevent Double Refund / Race Conditions
        const lockedPayout = await PayoutRecord.findOneAndUpdate(
            { orderId, status: { $in: ['pending', 'inprogress', 'in_progress', 'processing_lock', /^pending$/i, /^inprogress$/i, /^in_progress$/i] } },
            { $set: { status: 'processing_lock' } },
            { new: true }
        );

        if (!lockedPayout) {
            return res.status(400).json({
                success: false,
                message: 'Payment request is already processed or currently processing.',
            });
        }

        if (action === 'proceed') {
            return handlePayoutRoute(req, res, { db, dbState, payoutRef: null, payoutData: lockedPayout, orderId, FieldValue });
        }

        const userId = requestedUserId || String(payoutData.userId || '').trim();
        if (!userId) {
            return res.status(400).json({
                success: false,
                message: 'User ID missing for payout request',
            });
        }

        const redeemCode = String(req.body?.redeemCode || req.body?.code || req.body?.giftCode || '').trim();
        const refId = String(req.body?.refId || req.body?.referenceId || req.body?.txnId || '').trim();

        if (action === 'mark_success' || action === 'success') {
            const updateFields = { status: 'success', processTimestamp: now };
            if (redeemCode) {
                updateFields.redeemCode = redeemCode;
                updateFields.giftCode = redeemCode;
            }
            if (refId) {
                updateFields.refId = refId;
                updateFields.referenceId = refId;
                updateFields.txnId = refId;
            }

            try {
                await PayoutRecord.updateOne(
                    { orderId },
                    { $set: updateFields }
                );
            } catch (mErr) {
                console.error('🔥 Failed to update PayoutRecord in MongoDB:', mErr);
            }

            try {
                await PayoutHistory.updateOne(
                    { orderId },
                    { $set: updateFields }
                );
            } catch (mErr) {
                console.error('🔥 Failed to update PayoutHistory in MongoDB:', mErr);
            }

            try {
                let notifyBody = `Your payout request of ₹${payoutData.amount || ''} has been completed!`;
                if (redeemCode && refId) {
                    notifyBody = `Your payout request of ₹${payoutData.amount || ''} is completed! Code: ${redeemCode} | Ref ID: ${refId}`;
                } else if (redeemCode) {
                    notifyBody = `Your payout request of ₹${payoutData.amount || ''} is completed! Code: ${redeemCode}`;
                } else if (refId) {
                    notifyBody = `Your payout request of ₹${payoutData.amount || ''} is completed! Ref ID: ${refId}`;
                }

                await sendNotificationViaApi({
                    title: 'Redeem Successful',
                    body: notifyBody,
                    userId: userId,
                    type: 'payment',
                });
            } catch (notifyErr) {
                console.warn('⚠️ Success notification failed:', notifyErr?.message || notifyErr);
            }

            try {
                const { checkAndNotifyPendingPaymentsCleared } = require('../services/alertService');
                setImmediate(() => {
                    checkAndNotifyPendingPaymentsCleared('Manual Payout Completed').catch(() => {});
                });
            } catch (_) {}

            return res.json({
                success: true,
                status: 'success',
                message: 'Payout marked as completed successfully!',
            });
        }

        await connectMongo();
        const userSnap = await User.findOne({ userId }).lean();

        if (!userSnap) {
            return res.status(404).json({
                success: false,
                message: 'User not found',
            });
        }

        const rejectReason = String(req.body?.reason || req.body?.rejectReason || '').trim();
        const refundCoinsRaw = Number(payoutData.coins);
        const refundCoins = Number.isFinite(refundCoinsRaw) ? refundCoinsRaw : 0;

        if (payoutData.coinsRefunded !== true && refundCoins > 0) {
            await User.updateOne({ userId }, { $inc: { coins: refundCoins } });
        }

        const failureMessage = rejectReason ? `Redeem Failed: ${rejectReason}` : 'Redeem Failed';

        try {
            await PayoutRecord.updateOne(
                { $or: [{ orderId }, { _id: lockedPayout._id }] },
                {
                    $set: {
                        status: 'failed',
                        message: failureMessage,
                        rejectReason: rejectReason || '',
                        failureReason: rejectReason || '',
                        coinsRefunded: true,
                        processTimestamp: now,
                    }
                }
            );
        } catch (mErr) {
            console.error('🔥 Failed to update PayoutRecord in MongoDB:', mErr);
        }

        try {
            await PayoutHistory.updateOne(
                { orderId },
                {
                    $set: {
                        status: 'failed',
                        message: failureMessage,
                        rejectReason: rejectReason || '',
                        failureReason: rejectReason || '',
                        processTimestamp: now,
                    }
                }
            );
        } catch (mErr) {
            console.error('🔥 Failed to update PayoutHistory in MongoDB:', mErr);
        }

        try {
            const notifyBody = rejectReason
                ? `Redeem Declined: ${rejectReason}. Coins refunded.`
                : 'Redeem Declined. Refund has been issued.';

            await sendNotificationViaApi({
                title: 'Redeem Declined',
                body: notifyBody,
                userId: userId,
                type: 'payment',
                data: {
                    type: 'payment',
                    status: 'failed',
                    reason: rejectReason || '',
                }
            });
        } catch (notifyErr) {
            console.warn('⚠️ Rejection notification failed:', notifyErr?.message || notifyErr);
        }

        try {
            const { checkAndNotifyPendingPaymentsCleared } = require('../services/alertService');
            setImmediate(() => {
                checkAndNotifyPendingPaymentsCleared('Payout Rejected').catch(() => {});
            });
        } catch (_) {}

        return res.json({
            success: true,
            status: 'failed',
            message: rejectReason
                ? `Payout rejected (${rejectReason}) and coins refunded successfully.`
                : 'Payout rejected and coins refunded successfully.',
        });
    } catch (err) {
        console.error('❌ Handle payout error:', err);
        return res.status(500).json({
            success: false,
            message: 'Failed to handle payout request',
        });
    }
});

// BULK REJECT PENDING PAYOUTS
router.post('/handle-payout-bulk-reject', adminAuth, checkPermission('payouts'), async (req, res) => {
    try {
        await connectMongo();
        const app = String(req.body?.app || req.body?.selectedApp || '').trim();
        const orderIds = Array.isArray(req.body?.orderIds) ? req.body.orderIds.map(id => String(id).trim()).filter(Boolean) : [];
        const rejectAll = req.body?.rejectAll === true || req.body?.rejectAll === 'true';
        const rejectReason = String(req.body?.reason || req.body?.rejectReason || 'Bulk Declined by Admin').trim();

        if (!app) {
            return res.status(400).json({ success: false, message: 'App identifier is required' });
        }

        const query = {
            status: { $in: ['pending', 'inprogress', 'in_progress', 'processing_lock', /^pending$/i, /^inprogress$/i, /^in_progress$/i] }
        };

        if (!rejectAll) {
            if (orderIds.length === 0) {
                return res.status(400).json({ success: false, message: 'No payout order IDs provided to reject' });
            }
            query.orderId = { $in: orderIds };
        } else if (app && app !== 'all') {
            query.appName = { $regex: new RegExp(`^${app.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}$`, 'i') };
        }

        const pendingPayouts = await PayoutRecord.find(query).lean();
        if (pendingPayouts.length === 0) {
            return res.json({ success: true, count: 0, message: 'No eligible pending payouts found to reject.' });
        }

        const now = new Date();
        const failureMessage = rejectReason ? `Redeem Failed: ${rejectReason}` : 'Redeem Failed';
        let rejectedCount = 0;

        for (const payout of pendingPayouts) {
            const orderId = payout.orderId;
            const userId = String(payout.userId || '').trim();

            // 🛡️ Atomic Status Lock
            const locked = await PayoutRecord.findOneAndUpdate(
                { _id: payout._id, status: { $in: ['pending', 'inprogress', 'in_progress', 'processing_lock', /^pending$/i, /^inprogress$/i, /^in_progress$/i] } },
                { $set: { status: 'processing_lock' } },
                { new: true }
            );

            if (!locked) continue;

            const refundCoins = Number(payout.coins);
            if (payout.coinsRefunded !== true && Number.isFinite(refundCoins) && refundCoins > 0 && userId) {
                await User.updateOne({ userId }, { $inc: { coins: refundCoins } });
            }

            const updateDoc = {
                status: 'failed',
                message: failureMessage,
                rejectReason: rejectReason,
                failureReason: rejectReason,
                coinsRefunded: true,
                processTimestamp: now,
            };

            await PayoutRecord.updateOne({ $or: [{ _id: payout._id }, { orderId }] }, { $set: updateDoc }).catch(err => console.error('🔥 PayoutRecord update error:', err));
            await PayoutHistory.updateOne({ orderId }, { $set: updateDoc }, { upsert: true }).catch(err => console.error('🔥 PayoutHistory update error:', err));

            if (userId) {
                sendNotificationViaApi({
                    title: 'Redeem Declined',
                    body: `Redeem Declined: ${rejectReason}. Coins refunded.`,
                    userId: userId,
                    type: 'payment',
                    data: { type: 'payment', status: 'failed', reason: rejectReason }
                }).catch(() => null);
            }

            rejectedCount++;
        }

        if (rejectedCount > 0) {
            try {
                const { checkAndNotifyPendingPaymentsCleared } = require('../services/alertService');
                setImmediate(() => {
                    checkAndNotifyPendingPaymentsCleared(`Bulk Rejected (${rejectedCount} Payouts)`).catch(() => {});
                });
            } catch (_) {}
        }

        return res.json({
            success: true,
            count: rejectedCount,
            message: `Successfully rejected ${rejectedCount} payout requests and refunded coins.`
        });
    } catch (err) {
        console.error('❌ Error in handle-payout-bulk-reject:', err);
        return res.status(500).json({ success: false, message: err.message || 'Failed to bulk reject payouts' });
    }
});

cron.schedule('*/1 * * * *', async () => {
    console.log('⏰ Running auto payout job...');

    try {
        await connectMongo();

        const firebaseServices = await FirebaseService.find(
            {},
            { _id: 0, appName: 1, serviceAccount: 1 }
        );

        for (const service of firebaseServices) {
            const { appName, serviceAccount } = service;

            if (!appName || !serviceAccount) continue;

            const firebase = getOrInitFirebase(appName, serviceAccount);
            const db = firebase.firestore();

            try {
                await connectMongo();
                const autoMethodsDocs = await WalletCatalog.find({
                    appName,
                    autoPayment: true
                }).select('methodId').lean();

                const autoMethods = autoMethodsDocs.map(doc => doc.methodId);
                if (!autoMethods.length) continue;

                const payoutSnap = await PayoutRecord.find({
                    appName,
                    status: 'pending',
                    methodName: { $in: autoMethods }
                }).limit(5).lean();

                for (const doc of payoutSnap) {
                    let statusCode = null;

                    const dummyRes = {
                        status: (code) => {
                            statusCode = code;
                            return dummyRes;
                        },
                        send: (data) => {
                            console.log('res.send:', data);
                        },
                        json: (data) => {
                            console.log('res.json:', data);
                        },
                        redirect: (url) => {
                            console.log('res.redirect:', url);
                        }
                    };

                    try {
                        await handlePayoutRoute(null, dummyRes, {
                            db,
                            dbState: { appName, firebase },
                            payoutRef: null,
                            payoutData: doc,
                            orderId: doc.orderId,
                            FieldValue,
                        });

                        console.log(`✅ Payout processed: ${appName} - ${doc.orderId}`);

                    } catch (err) {
                        console.error(
                            `❌ Payout error: ${appName} - ${doc.id}`,
                            err
                        );
                    }
                }

            } catch (err) {
                console.error(`❌ Error processing ${appName}:`, err);
            }
        }

        console.log('🏁 Auto payout job finished');

    } catch (err) {
        console.error('🔥 Auto payout cron error:', err);
    }
});

// Unusual Activity Detection Cron (runs every hour at :30)
cron.schedule('30 * * * *', async () => {
    console.log('⏰ Starting unusual activity scan...');

    if (process.env.NODE_ENV === 'debug') {
        console.log('⚠️ Skipping unusual activity scan in debug mode');
        return;
    }

    try {
        await connectMongo();

        const firebaseServices = await FirebaseService.find(
            {},
            { _id: 0, appName: 1, serviceAccount: 1 }
        );

        const todayStart = getTodayStartIST();
        const todayKey = DateTime.now().setZone('Asia/Kolkata').toFormat('yyyy-MM-dd');

        for (const service of firebaseServices) {
            const { appName, serviceAccount } = service;
            if (!appName || !serviceAccount) continue;

            try {
                await connectMongo();
                const appDataDoc = await AppData.findOne({ appName }).lean();
                const appData = appDataDoc || {};

                // a) Read & Earn logs (last 24h)
                const twentyFourHoursAgo = new Date(Date.now() - 24 * 60 * 60 * 1000);
                const readEarnUsers = await ReadEarnLogs.distinct('userId', {
                    appName,
                    createdAt: { $gte: twentyFourHoursAgo }
                });
                readEarnUsers.forEach(id => activeUserIds.add(id));

                // b) Watch & Earn / Daily Task completions (today)
                const postbackUsers = await PostbackLogs.distinct('userId', {
                    appName,
                    completedAt: { $gte: todayStart }
                });
                postbackUsers.forEach(id => activeUserIds.add(id));

                // c) Game Play logs (today)
                let gamePlayUsers = [];
                try {
                    gamePlayUsers = await GamePlayLogs.distinct('userId', {
                        dayKey: todayKey
                    });
                } catch (e) { }
                gamePlayUsers.forEach(id => activeUserIds.add(id));



                // e) Users with withdrawals today
                try {
                    const withdrawalsMongo = await PayoutRecord.find({
                        appName,
                        status: 'success',
                        createdAt: { $gte: todayStart }
                    }).lean();
                    withdrawalsMongo.forEach(doc => {
                        if (doc.userId) activeUserIds.add(doc.userId);
                    });
                } catch (wErr) { }


                const candidateIds = Array.from(activeUserIds).filter(Boolean);
                console.log(`Scanning ${candidateIds.length} active/potential abusers for app: ${appName}`);

                // Load static configurations once outside the user loop
                const games = await PlayGames.find({ enabled: true }).lean();
                const tasks = await DailyTask.find({ offerType: 'DailyTask' }).select('offerId offerName dailyReset').lean();
                const taskMap = {};
                for (const task of tasks) {
                    taskMap[task.offerId] = task;
                }
                const readEarnConfig = await ReadEarn.findOne({}).sort({ updatedAt: -1 }).lean();
                const readEarnLimit = readEarnConfig ? (readEarnConfig.limits || 5) : 5;

                let userDocsMap = {};
                if (candidateIds.length > 0) {
                    try {
                        const usersList = await User.find({ userId: { $in: candidateIds } }).lean();
                        usersList.forEach(u => {
                            userDocsMap[u.userId] = u;
                        });
                    } catch (fsErr) {
                        console.error("Error fetching user documents in bulk:", fsErr);
                    }
                }

                // Get currently flagged suspicious userIds to avoid redundant findOneAndDelete operations
                const existingSuspicious = await SuspiciousActivity.distinct('userId', { appName });
                const existingSuspiciousSet = new Set(existingSuspicious);

                // Bulk query and count successful payouts for today in MongoDB
                const payoutCounts = {};
                if (candidateIds.length > 0) {
                    try {
                        const agg = await PayoutRecord.aggregate([
                            {
                                $match: {
                                    appName,
                                    userId: { $in: candidateIds },
                                    status: 'success',
                                    createdAt: { $gte: todayStart }
                                }
                            },
                            {
                                $group: {
                                    _id: '$userId',
                                    count: { $sum: 1 }
                                }
                            }
                        ]);
                        for (const item of agg) {
                            payoutCounts[item._id] = item.count;
                        }
                    } catch (mErr) {
                        console.error('🔥 Failed to aggregate PayoutRecord counts in MongoDB:', mErr);
                    }
                }


                // Cache game play logs, read logs and postback logs for candidates in bulk to reduce DB queries!
                const bulkWatchEarnLogs = await PostbackLogs.find({
                    appName,
                    userId: { $in: candidateIds },
                    offerType: 'WatchEarn',
                    completedAt: { $gte: todayStart }
                }).lean();

                const bulkDailyTaskLogs = await PostbackLogs.find({
                    appName,
                    userId: { $in: candidateIds },
                    offerType: 'DailyTask'
                }).sort({ completedAt: -1 }).lean();

                const bulkReadEarnLogs = await ReadEarnLogs.find({
                    appName,
                    userId: { $in: candidateIds },
                    createdAt: { $gte: twentyFourHoursAgo }
                }).lean();

                let bulkGamePlayLogs = [];
                try {
                    bulkGamePlayLogs = await GamePlayLogs.find({
                        userId: { $in: candidateIds }
                    }).lean();
                } catch (err) { }

                for (const userId of candidateIds) {
                    const userData = userDocsMap[userId];
                    if (!userData) continue;

                    const email = userData.email || '';
                    const allActivities = [];



                    // 3. Watch & Earn - Same offer multiple times today
                    const watchEarnLogs = bulkWatchEarnLogs.filter(log => log.userId === userId);
                    const watchEarnCounts = {};
                    for (const log of watchEarnLogs) {
                        if (!watchEarnCounts[log.offerId]) {
                            watchEarnCounts[log.offerId] = {
                                count: 0,
                                offerName: log.payload?.offerName || log.offerId,
                                payoutSum: 0
                            };
                        }
                        watchEarnCounts[log.offerId].count++;
                        watchEarnCounts[log.offerId].payoutSum += (Number(log.payout) || 1);
                    }
                    for (const [offerId, data] of Object.entries(watchEarnCounts)) {
                        if (data.count > 1) {
                            allActivities.push({
                                type: 'watch_earn',
                                details: `Watch & Earn offer '${data.offerName}' completed ${data.count} times today`,
                                coinValue: Math.round(data.payoutSum * 100),
                                detectedAt: new Date(),
                            });
                        }
                    }

                    // 4. Daily Task Exploit
                    const dailyTaskLogs = bulkDailyTaskLogs.filter(log => log.userId === userId);
                    const completionMap = {};
                    for (const log of dailyTaskLogs) {
                        const key = log.eventId ? `${log.offerId}:${log.eventId}` : log.offerId;
                        if (!completionMap[key]) {
                            completionMap[key] = {
                                offerId: log.offerId,
                                offerName: taskMap[log.offerId]?.offerName || log.offerId,
                                dailyReset: taskMap[log.offerId]?.dailyReset || false,
                                count: 0,
                                lastCompletedAt: null,
                                payoutSum: 0
                            };
                        }
                        completionMap[key].count++;
                        completionMap[key].payoutSum += (Number(log.payout) || 1);
                        if (!completionMap[key].lastCompletedAt || log.completedAt > completionMap[key].lastCompletedAt) {
                            completionMap[key].lastCompletedAt = log.completedAt;
                        }
                    }
                    for (const [key, data] of Object.entries(completionMap)) {
                        const isOneTimeTask = data.dailyReset === false;
                        const completedMultipleTimes = data.count > 1;
                        const completedToday = data.lastCompletedAt && data.lastCompletedAt >= todayStart;

                        if (isOneTimeTask && completedMultipleTimes) {
                            allActivities.push({
                                type: 'daily_task',
                                details: `One-time task '${data.offerName}' completed ${data.count} times`,
                                coinValue: Math.round(data.payoutSum * 100),
                                detectedAt: new Date(),
                            });
                        } else if (completedToday && completedMultipleTimes) {
                            allActivities.push({
                                type: 'daily_task',
                                details: `Task '${data.offerName}' completed ${data.count} times today`,
                                coinValue: Math.round(data.payoutSum * 100),
                                detectedAt: new Date(),
                            });
                        }
                    }

                    // 5. Play Games Exploit
                    for (const game of games) {
                        const gameId = String(game._id);
                        const userPlayLogs = bulkGamePlayLogs.filter(log => log.userId === userId && log.offerId === gameId);

                        if (game.maxPlaysPerUser > 0 && userPlayLogs.length > game.maxPlaysPerUser) {
                            allActivities.push({
                                type: 'play_games',
                                details: `Game '${game.offerName}': ${userPlayLogs.length} plays (lifetime limit: ${game.maxPlaysPerUser})`,
                                coinValue: userPlayLogs.length * (game.payout || 0) * 100,
                                detectedAt: new Date(),
                            });
                        }

                        if (game.dailyEnabled && game.maxPlaysPerDay > 0) {
                            const todayLogs = userPlayLogs.filter(log => log.dayKey === todayKey);
                            if (todayLogs.length > game.maxPlaysPerDay) {
                                allActivities.push({
                                    type: 'play_games',
                                    details: `Game '${game.offerName}': ${todayLogs.length} plays today (daily limit: ${game.maxPlaysPerDay})`,
                                    coinValue: todayLogs.length * (game.payout || 0) * 100,
                                    detectedAt: new Date(),
                                });
                            }
                        }
                    }

                    // 6. Read & Earn Exploit
                    const userReadLogs = bulkReadEarnLogs.filter(log => log.userId === userId);
                    const readLogs = userReadLogs.length;
                    if (readLogs > readEarnLimit) {
                        const totalCoins = userReadLogs.reduce((sum, log) => sum + Math.round((Number(log.payout) || 1) * 100), 0);
                        allActivities.push({
                            type: 'read_earn',
                            details: `Completed ${readLogs} Read & Earn offers in 24h (limit: ${readEarnLimit})`,
                            coinValue: totalCoins,
                            detectedAt: new Date(),
                        });
                    }

                    // 7. Withdrawal Exploit
                    const dailyMaxPayout = appData.dailyMaxPayout !== undefined ? appData.dailyMaxPayout : 0;
                    const count = payoutCounts[userId] || 0;
                    if (count > dailyMaxPayout) {
                        allActivities.push({
                            type: 'withdrawal',
                            details: `${count} successful withdrawals today (limit: ${dailyMaxPayout})`,
                            coinValue: 0,
                            detectedAt: new Date(),
                        });
                    }

                    if (allActivities.length > 0) {
                        await SuspiciousActivity.findOneAndUpdate(
                            { appName, userId },
                            {
                                appName,
                                userId,
                                email,
                                activities: allActivities,
                                lastUpdated: new Date(),
                                isBlocked: userData.blocked || false,
                            },
                            { upsert: true, returnDocument: 'after' }
                        );
                    } else if (existingSuspiciousSet.has(userId)) {
                        await SuspiciousActivity.findOneAndDelete({ appName, userId });
                    }
                }

                console.log(`✅ Scan completed for app: ${appName}`);
            } catch (err) {
                console.error(`❌ Error scanning app ${appName}:`, err);
            }
        }

        console.log('⏰ All unusual activity scans completed');
    } catch (err) {
        console.error('❌ Unusual activity scan failed:', err);
    }
}, {
    timezone: 'Asia/Kolkata',
});

// Recalculate and update coins leaderboard in Firestore
async function updateLeaderboards() {
    console.log('🏆 Recalculating Leaderboard (Coins) for all apps...');
    try {
        await connectMongo();
        const services = await FirebaseService.find({}).lean();
        for (const service of services) {
            const { appName, serviceAccount } = service;
            if (!appName || !serviceAccount) continue;

            const firebase = getOrInitFirebase(appName, serviceAccount);
            const db = firebase.firestore();

            // 1. Calculate Daily IST Window (starts at 8:00 PM / 20:00 IST)
            const now = DateTime.now().setZone('Asia/Kolkata');
            let start = now.set({
                hour: 20,
                minute: 0,
                second: 0,
                millisecond: 0,
            });

            if (now < start) start = start.minus({ days: 1 });
            const startDate = start.toJSDate();

            // 2. Query MongoDB RewardHistory for sum of coins
            const results = await RewardHistory.aggregate([
                {
                    $match: {
                        appName,
                        timestamp: { $gte: startDate }
                    }
                },
                {
                    $group: {
                        _id: "$userId",
                        totalCoins: { $sum: "$coins" }
                    }
                },
                {
                    $sort: { totalCoins: -1 }
                },
                {
                    $limit: 20
                }
            ]);

            const userIds = results.map(r => r._id);
            const users = await User.find({ userId: { $in: userIds } }).lean();
            const usersMap = {};
            users.forEach(u => { usersMap[u.userId] = u; });

            const toppers = results.map(row => {
                const u = usersMap[row._id] || {};
                return {
                    userId: row._id,
                    name: u.displayName || u.name || 'User',
                    photoUrl: u.photoUrl || '',
                    totalCoins: row.totalCoins || 0,
                    totalReferrals: 0
                };
            });

            await Leaderboard.findOneAndUpdate(
                { type: 'coins' },
                { toppers, updatedAt: new Date() },
                { upsert: true }
            );

            console.log(`✅ Updated coins leaderboard for ${appName} with ${toppers.length} toppers in MongoDB.`);
        }
    } catch (err) {
        console.error('🔥 Leaderboard update failed:', err);
    }
}

// Scheduled leaderboard updates (runs every 15 minutes)
cron.schedule('*/15 * * * *', async () => {
    try {
        await updateLeaderboards();
    } catch (err) {
        console.error('🔥 Leaderboard cron error:', err);
    }
});

// Run leaderboard update immediately on server load
updateLeaderboards().catch(err => {
    console.error('🔥 Initial leaderboard generation failed:', err);
});

// =================== Promo Code Management =================================

// Create Promo Code API
router.post('/createPromoCode', adminAuth, checkPermission('promoCodes'), async (req, res) => {
    try {
        const {
            appName,
            code,
            reward,
            maxRedemptions,
            installRequired,
            timerSeconds,
            targetPackage,
            installUrl,
            enable2x,
            adProvider,
            instructions,
            expiresAt
        } = req.body;

        if (!appName || !code || !reward || !maxRedemptions) {
            return res.status(400).json({
                success: false,
                message: 'Missing required fields: appName, code, reward, maxRedemptions'
            });
        }

        await connectMongo();
        const PromoCode = require('../admin/models/promoCode');
        const codeId = code.toUpperCase();

        const existingCode = await PromoCode.findOne({ appName, code: codeId });
        if (existingCode) {
            return res.status(409).json({
                success: false,
                message: `Promo code ${codeId} already exists`
            });
        }

        const parsedExpiry = expiresAt ? new Date(expiresAt) : null;
        const validExpiry = parsedExpiry && !isNaN(parsedExpiry.getTime()) ? parsedExpiry : null;

        const promoData = await PromoCode.create({
            appName,
            code: codeId,
            reward: Number(reward),
            maxRedemptions: Number(maxRedemptions),
            redeemedCount: 0,
            active: true,
            installRequired: installRequired === true || installRequired === 'true',
            timerSeconds: Number(timerSeconds) > 0 ? Number(timerSeconds) : 30,
            targetPackage: String(targetPackage || '').trim(),
            installUrl: String(installUrl || '').trim(),
            enable2x: enable2x === true || enable2x === 'true',
            adProvider: String(adProvider || 'rewarded').trim().toLowerCase(),
            instructions: String(instructions || '').trim(),
            expiresAt: validExpiry
        });

        return res.status(200).json({
            success: true,
            message: `Promo code ${codeId} created successfully`,
            data: promoData
        });

    } catch (error) {
        console.error('🔥 Error creating promo code:', error);
        return res.status(500).json({
            success: false,
            message: 'Internal Server Error'
        });
    }
});

router.get('/promo-codes', adminAuth, checkPermission('promoCodes'), async (req, res) => {
    const firebaseServices = await FirebaseService.find().sort({ displayName: 1 });

    res.render('promo/manage', {
        firebaseServices,
        photo: req.user?.photo || '👤'
    });
});

router.post('/getPromoCodes', adminAuth, checkPermission('promoCodes'), async (req, res) => {
    try {
        const { appName } = req.body;
        await connectMongo();
        const PromoCode = require('../admin/models/promoCode');

        const promosDocs = await PromoCode.find({ appName }).sort({ createdAt: -1 }).lean();

        const promos = promosDocs.map(d => ({
            id: d._id.toString(),
            code: d.code,
            reward: d.reward,
            maxRedemptions: d.maxRedemptions,
            redeemedCount: d.redeemedCount || 0,
            active: d.active,
            installRequired: d.installRequired || false,
            timerSeconds: d.timerSeconds !== undefined ? d.timerSeconds : 30,
            targetPackage: d.targetPackage || '',
            installUrl: d.installUrl || '',
            enable2x: d.enable2x || false,
            adProvider: d.adProvider || 'rewarded',
            instructions: d.instructions || '',
            expiresAt: d.expiresAt || null,
            createdAt: d.createdAt,
        }));

        res.json({ success: true, promos });
    } catch (err) {
        res.status(500).json({ success: false });
    }
});

router.post('/updatePromoCode', adminAuth, checkPermission('promoCodes'), async (req, res) => {
    try {
        const {
            appName,
            code,
            reward,
            maxRedemptions,
            active,
            installRequired,
            timerSeconds,
            targetPackage,
            installUrl,
            enable2x,
            adProvider,
            instructions,
            expiresAt
        } = req.body;
        await connectMongo();
        const PromoCode = require('../admin/models/promoCode');

        const parsedExpiry = expiresAt ? new Date(expiresAt) : null;
        const validExpiry = parsedExpiry && !isNaN(parsedExpiry.getTime()) ? parsedExpiry : null;

        await PromoCode.updateOne(
            { appName, code: String(code).toUpperCase() },
            {
                $set: {
                    reward: Number(reward),
                    maxRedemptions: Number(maxRedemptions),
                    active: active === true || active === 'true',
                    installRequired: installRequired === true || installRequired === 'true',
                    timerSeconds: Number(timerSeconds) > 0 ? Number(timerSeconds) : 30,
                    targetPackage: String(targetPackage || '').trim(),
                    installUrl: String(installUrl || '').trim(),
                    enable2x: enable2x === true || enable2x === 'true',
                    adProvider: String(adProvider || 'rewarded').trim().toLowerCase(),
                    instructions: String(instructions || '').trim(),
                    expiresAt: validExpiry
                }
            }
        );

        res.json({ success: true, message: 'Promo updated successfully' });
    } catch (err) {
        console.error('🔥 Error updating promo code:', err);
        res.status(500).json({ success: false });
    }
});

// ======================== PROMO SCHEDULER (TELEGRAM) ========================

router.get('/api/promo-scheduler', adminAuth, checkPermission('promoCodes'), async (req, res) => {
    try {
        const appName = String(req.query.appName || '').trim();
        if (!appName) {
            return res.status(400).json({ success: false, message: 'appName is required' });
        }
        await connectMongo();
        const PromoScheduler = require('../admin/models/promoScheduler');
        let scheduler = await PromoScheduler.findOne({ appName }).lean();
        if (!scheduler) {
            scheduler = {
                appName,
                enabled: false,
                scheduleTime: '10:00',
                codePrefix: 'EG',
                reward: 50,
                maxRedemptions: 100,
                installRequired: false,
                timerSeconds: 30,
                targetPackage: '',
                installUrl: '',
                enable2x: false,
                adProvider: 'none',
                instructions: '',
                expiryHours: 0,
                expiresAt: null,
                telegramBotToken: '',
                telegramChatId: '',
                messageTemplate: '🎁 New Daily Promo Code!\n\nCode: `{code}`\nReward: {coins} Coins\nMax Users: {maxUsers}\n\nRedeem fast in the app!'
            };
        }
        res.json({ success: true, scheduler });
    } catch (err) {
        console.error('🔥 Error fetching promo scheduler:', err);
        res.status(500).json({ success: false, message: 'Failed to load scheduler' });
    }
});

router.post('/api/promo-scheduler/save', adminAuth, checkPermission('promoCodes'), async (req, res) => {
    try {
        const {
            appName,
            enabled,
            scheduleTime,
            codePrefix,
            reward,
            maxRedemptions,
            installRequired,
            timerSeconds,
            targetPackage,
            installUrl,
            enable2x,
            adProvider,
            instructions,
            expiryHours,
            expiresAt,
            telegramBotToken,
            telegramChatId,
            messageTemplate
        } = req.body;

        const cleanApp = String(appName || '').trim();
        if (!cleanApp) {
            return res.status(400).json({ success: false, message: 'appName is required' });
        }

        const timeVal = String(scheduleTime || '10:00').trim();
        if (!/^([01]\d|2[0-3]):([0-5]\d)$/.test(timeVal)) {
            return res.status(400).json({ success: false, message: 'Invalid scheduleTime (use HH:mm 24h format)' });
        }

        await connectMongo();
        const PromoScheduler = require('../admin/models/promoScheduler');

        const existing = await PromoScheduler.findOne({ appName: cleanApp }).lean();

        const parsedSchExpiry = expiresAt ? new Date(expiresAt) : null;
        const validSchExpiry = parsedSchExpiry && !isNaN(parsedSchExpiry.getTime()) ? parsedSchExpiry : null;

        const updateData = {
            appName: cleanApp,
            enabled: Boolean(enabled),
            scheduleTime: timeVal,
            codePrefix: String(codePrefix || 'EG').trim().toUpperCase().replace(/[^A-Z0-9]/g, '').slice(0, 8) || 'EG',
            reward: Math.max(1, Number(reward) || 50),
            maxRedemptions: Math.max(1, Number(maxRedemptions) || 100),
            installRequired: Boolean(installRequired),
            timerSeconds: Math.max(0, Number(timerSeconds) || 30),
            targetPackage: String(targetPackage || '').trim(),
            installUrl: String(installUrl || '').trim(),
            enable2x: Boolean(enable2x),
            adProvider: String(adProvider || 'none').trim(),
            instructions: String(instructions || '').trim(),
            expiryHours: Math.max(0, Number(expiryHours) || 0),
            expiresAt: validSchExpiry,
            telegramBotToken: String(telegramBotToken || '').trim(),
            telegramChatId: String(telegramChatId || '').trim(),
            messageTemplate: String(messageTemplate || '').trim() || '🎁 New Daily Promo Code!\n\nCode: `{code}`\nReward: {coins} Coins\nMax Users: {maxUsers}\n\nRedeem fast in the app!'
        };

        // Allow running today if scheduleTime changed or scheduler was re-enabled
        if (!existing || existing.scheduleTime !== timeVal || (!existing.enabled && Boolean(enabled))) {
            updateData.lastRunDateStr = '';
        }

        const scheduler = await PromoScheduler.findOneAndUpdate(
            { appName: cleanApp },
            { $set: updateData },
            { upsert: true, new: true }
        );

        res.json({ success: true, message: 'Promo scheduler saved successfully', scheduler });
    } catch (err) {
        console.error('🔥 Error saving promo scheduler:', err);
        res.status(500).json({ success: false, message: err.message || 'Failed to save scheduler' });
    }
});

router.post('/api/promo-scheduler/run-now', adminAuth, checkPermission('promoCodes'), async (req, res) => {
    try {
        const cleanApp = String(req.body.appName || '').trim();
        if (!cleanApp) {
            return res.status(400).json({ success: false, message: 'appName is required' });
        }

        await connectMongo();
        const PromoScheduler = require('../admin/models/promoScheduler');
        const { executePromoSchedule } = require('../services/promoSchedulerService');

        const scheduler = await PromoScheduler.findOne({ appName: cleanApp });
        if (!scheduler) {
            return res.status(404).json({ success: false, message: 'Save scheduler settings first before running.' });
        }

        const result = await executePromoSchedule(scheduler, { isTest: true });
        if (!result.success) {
            return res.status(400).json(result);
        }
        res.json(result);
    } catch (err) {
        console.error('🔥 Error running promo scheduler now:', err);
        res.status(500).json({ success: false, message: err.message || 'Failed to run scheduler' });
    }
});

router.post('/deletePromoCode', adminAuth, checkPermission('promoCodes'), async (req, res) => {
    try {
        const { appName, code } = req.body;
        await connectMongo();
        const PromoCode = require('../admin/models/promoCode');

        await PromoCode.deleteOne({ appName, code: String(code).toUpperCase() });

        res.json({ success: true });
    } catch {
        res.status(500).json({ success: false });
    }
});

router.post('/bulkDeletePromoCodes', adminAuth, checkPermission('promoCodes'), async (req, res) => {
    try {
        const { appName, codes } = req.body;
        if (!appName || !Array.isArray(codes) || !codes.length) {
            return res.status(400).json({ success: false, message: 'Invalid appName or codes' });
        }
        await connectMongo();
        const PromoCode = require('../admin/models/promoCode');
        const formattedCodes = codes.map(c => String(c).toUpperCase());
        const result = await PromoCode.deleteMany({ appName, code: { $in: formattedCodes } });
        res.json({ success: true, count: result.deletedCount });
    } catch (err) {
        res.status(500).json({ success: false, message: err.message });
    }
});


// =================== DAILY TASK MANAGEMENT ==========================
async function getCachedCountries() {
    try {
        const cached = await cacheService.get('admin:countries');
        if (Array.isArray(cached) && cached.length > 0) return cached;
    } catch (_) {}

    const normalizeCountries = (list) => {
        if (!Array.isArray(list)) return [];
        return list.map(c => {
            if (c.cca2) {
                return { code: c.cca2, name: c.name?.common, flag: c.flags?.svg || c.flags?.png };
            }
            if (c.iso2) {
                return { code: c.iso2, name: c.name, flag: c.flag };
            }
            return null;
        })
            .filter(c => c && c.code && c.name && c.flag)
            .sort((a, b) => a.name.localeCompare(b.name));
    };

    let countries = [];
    try {
        const response = await axios.get('https://restcountries.com/v3.1/all?fields=name,cca2,flags', { timeout: 2500 });
        countries = normalizeCountries(response?.data);
        if (countries.length === 0) throw new Error('empty');
    } catch (_) {
        try {
            const fb = await axios.get('https://countriesnow.space/api/v0.1/countries/flag/images', { timeout: 2500 });
            countries = normalizeCountries(fb?.data?.data);
        } catch (fbErr) {
            console.error('Country API fallback failed:', fbErr.message || fbErr);
        }
    }

    if (countries.length > 0) {
        try { await cacheService.set('admin:countries', countries, 86400); } catch (_) {}
    }
    return countries;
}

router.get('/add-daily-task', adminAuth, checkPermission('dailyTasks'), async (_, res) => {
    const countries = await getCachedCountries();

    try {
        await connectMongo();

        // Seed default categories if none exist
        const count = await DailyTaskCategory.countDocuments();
        if (count === 0) {
            const defaults = [
                "Multi Task",
                "Youtube Video",
                "Youtube Shorts",
                "Instagram Reels",
                "Install",
                "Register",
                "Other"
            ];
            await DailyTaskCategory.insertMany(defaults.map(name => ({ name })));
        }

        const categories = await DailyTaskCategory.find().sort({ name: 1 }).lean();

        return res.render('daily-task/add', { countries, categories, isWatchEarnPage: false });
    } catch (err) {
        console.error('Error loading add-daily-task page:', err.message || err);
        return res.render('daily-task/add', { countries, categories: [], isWatchEarnPage: false });
    }
});

router.get('/add-watch-earn', adminAuth, checkPermission('watchEarn', 'dailyTasks'), async (req, res) => {
    const countries = await getCachedCountries();

    try {
        await connectMongo();

        const count = await DailyTaskCategory.countDocuments();
        if (count === 0) {
            const defaults = [
                "Multi Task",
                "Youtube Video",
                "Youtube Shorts",
                "Instagram Reels",
                "Install",
                "Register",
                "Other"
            ];
            await DailyTaskCategory.insertMany(defaults.map(name => ({ name })));
        }

        const categories = await DailyTaskCategory.find().sort({ name: 1 }).lean();

        return res.render('watch-earn/add', { countries, categories, isWatchEarnPage: true });
    } catch (err) {
        console.error('Error loading add-watch-earn page:', err.message || err);
        return res.render('watch-earn/add', { countries, categories: [], isWatchEarnPage: true });
    }
});

// HELPER: Send push notification when a daily task is added or made live
async function dispatchDailyTaskNotification(task) {
    if (!task || !task.enabled) return;
    try {
        const { sendNotificationViaApi } = require('../admin/middlewares/send-notification-api');
        if (typeof sendNotificationViaApi !== 'function') return;

        const isWatchEarn = String(task.offerType || '').trim().toLowerCase() === 'watchearn';
        const coins = Number(task.coins || task.payout || 0);
        const taskName = String(task.offerName || 'Daily Task').trim();
        const coinsText = coins > 0 ? `+${coins} Coins` : 'Huge Rewards';

        const title = isWatchEarn ? 'New Video Task Live! 🎬' : 'New Daily Task Live! 🎯';
        const body = `Complete "${taskName}" and earn ${coinsText}! Tap to start. ⚡`;

        const notifImage = String(task.bannerPath || task.imagePath || '').trim();
        const screenType = isWatchEarn ? 'watch_earn_category' : 'daily_tasks';

        const payloadData = {
            type: screenType,
            screen: screenType,
            offerId: String(task.offerId || ''),
            offerName: taskName,
            coins: String(coins),
        };

        if (task.productionType === 'testing') {
            const testUsers = Array.isArray(task.testUserIds) ? task.testUserIds : [];
            for (const uid of testUsers) {
                const cleanUid = String(uid || '').trim();
                if (!cleanUid) continue;
                await sendNotificationViaApi({
                    title: `[TEST] ${title}`,
                    body,
                    userId: cleanUid,
                    image: notifImage,
                    data: payloadData,
                }).catch(err => console.warn(`⚠️ Error sending test task push to ${cleanUid}:`, err.message));
            }
            console.log(`🔔 [DailyTaskNotification] Sent test push to ${testUsers.length} user(s) for "${taskName}"`);
        } else if (task.productionType === 'live') {
            // Broadcast push notification to all users (topic: 'all')
            const notifRes = await sendNotificationViaApi({
                title,
                body,
                image: notifImage,
                data: payloadData,
            });
            console.log(`🔔 [DailyTaskNotification] Broadcast push sent for "${taskName}" (offerId=${task.offerId}):`, notifRes?.success);
        }
    } catch (err) {
        console.error('⚠️ Error in dispatchDailyTaskNotification:', err.message);
    }
}

router.post('/add-daily-task', adminAuth, checkPermission('dailyTasks', 'watchEarn'), async (req, res) => {
    try {
        await connectMongo();

        const offerData = req.body || {};

        // Helper to normalize field that can be array or comma string
        const normalizeArrayField = (v) => {
            if (!v) return [];
            if (Array.isArray(v)) return v.map(x => String(x).trim()).filter(Boolean);
            if (typeof v === 'string') return v.split(',').map(x => String(x).trim()).filter(Boolean);
            return [];
        };

        // Parse & normalize inputs
        const countries = normalizeArrayField(offerData.countries);

        // Basic validation
        if (!countries || countries.length === 0) {
            return res.status(400).json({
                success: false,
                message: `❌ Please provide at least one country in 'countries'.`
            });
        }

        // normalize string OR array → array
        const normalizeStringArray = (v) => {
            if (!v) return [];

            if (Array.isArray(v))
                return v.map(x => String(x).trim()).filter(Boolean);

            if (typeof v === 'string')
                return v
                    .split(',')
                    .map(x => String(x).trim())
                    .filter(Boolean);

            return [];
        };

        // Numeric validations
        const payout = Number(offerData.payout);
        if (Number.isNaN(payout) || payout <= 0) {
            return res.status(400).json({
                success: false,
                message: '❌ Invalid payout. Must be a number > 0.'
            });
        }

        const trackingTime = offerData.trackingTime ? Number(offerData.trackingTime) : 0;

        const dailyCapLimit = (offerData.dailyCapLimit === null || offerData.dailyCapLimit === undefined || offerData.dailyCapLimit === '')
            ? null : Number(offerData.dailyCapLimit);
        if (dailyCapLimit !== null && (Number.isNaN(dailyCapLimit) || dailyCapLimit < 0)) {
            return res.status(400).json({
                success: false,
                message: '❌ Invalid dailyCapLimit. Must be null or a number >= 0.'
            });
        }

        const lifetimeCapLimit = (offerData.lifetimeCapLimit === null || offerData.lifetimeCapLimit === undefined || offerData.lifetimeCapLimit === '')
            ? null : Number(offerData.lifetimeCapLimit);
        if (lifetimeCapLimit !== null && (Number.isNaN(lifetimeCapLimit) || lifetimeCapLimit < 0)) {
            return res.status(400).json({
                success: false,
                message: '❌ Invalid lifetimeCapLimit. Must be null or a number >= 0.'
            });
        }

        // boolean fields
        const enabled = (offerData.enabled === true || offerData.enabled === 'true' || offerData.enabled === 1 || offerData.enabled === '1');
        const dailyReset = (offerData.dailyReset === true || offerData.dailyReset === 'true' || offerData.dailyReset === 1 || offerData.dailyReset === '1');
        const offerDescription =
            normalizeStringArray(offerData.offerDescription);

        // Parse events array
        let events = [];
        if (offerData.events && Array.isArray(offerData.events)) {
            events = offerData.events.map((e, index) => {
                const eventId = e.eventId || `event_${index + 1}`;
                const coins = Number(e.coins) || Number(e.payout) || 0;
                const minGapSeconds = Math.max(0, Number(e.minGapSeconds) || 0);
                const prerequisiteEventId = String(e.prerequisiteEventId || '').trim();
                return {
                    eventId: String(eventId).trim(),
                    name: String(e.name || `Event ${index + 1}`).trim(),
                    label: String(e.label || '').trim(),
                    coins: coins,
                    payout: coins,
                    minGapSeconds: minGapSeconds,
                    prerequisiteEventId: prerequisiteEventId,
                };
            }).filter(e => e.coins > 0);
        }

        if (!offerDescription.length) {
            return res.status(400).json({
                success: false,
                message: '❌ Offer description must contain at least one line.'
            });
        }

        const offerDisclaimer =
            normalizeStringArray(offerData.offerDisclaimer);


        // Parse & validate package/timer fields
        const packageEnabled = (offerData.packageEnabled === true || offerData.packageEnabled === 'true' || offerData.packageEnabled === 1 || offerData.packageEnabled === '1');
        const packageName = packageEnabled ? String(offerData.packageName || '').trim() : '';
        const timerEnabled = (offerData.timerEnabled === true || offerData.timerEnabled === 'true' || offerData.timerEnabled === 1 || offerData.timerEnabled === '1');

        const dailyRewardEnabled = timerEnabled && (offerData.dailyRewardEnabled === true || offerData.dailyRewardEnabled === 'true' || offerData.dailyRewardEnabled === 1 || offerData.dailyRewardEnabled === '1');
        const timerDuration = (timerEnabled && !dailyRewardEnabled) ? Number(offerData.timerDuration || 0) : 0;

        if (packageEnabled && !packageName) {
            return res.status(400).json({
                success: false,
                message: '❌ Package Name / App Package ID is required when Package verification is ON.'
            });
        }

        if (timerEnabled && !dailyRewardEnabled && (Number.isNaN(timerDuration) || timerDuration <= 0)) {
            return res.status(400).json({
                success: false,
                message: '❌ Timer Duration must be a positive number when Timer is ON.'
            });
        }

        // Parse and validate dailyRewards if dailyRewardEnabled is ON
        let dailyRewards = [];
        if (dailyRewardEnabled) {
            if (offerData.dailyRewards && Array.isArray(offerData.dailyRewards)) {
                dailyRewards = offerData.dailyRewards.map((step, index) => {
                    const day = Number(step.day) || (index + 1);
                    const duration = Number(step.timerDuration) || 0;
                    const coins = Number(step.coins) || 0;
                    const payout = coins / 100;
                    return { day, timerDuration: duration, coins, payout };
                });
            }
            if (dailyRewards.length === 0) {
                return res.status(400).json({
                    success: false,
                    message: '❌ Please add at least one step for Daily Reward Mode.'
                });
            }
            for (const r of dailyRewards) {
                if (r.timerDuration <= 0 || r.coins <= 0) {
                    return res.status(400).json({
                        success: false,
                        message: '❌ Duration and Coins for all Daily Steps must be greater than zero.'
                    });
                }
            }
        }

        const multiEventEnabled = (offerData.multiEventEnabled === true || offerData.multiEventEnabled === 'true' || offerData.multiEventEnabled === 1 || offerData.multiEventEnabled === '1');
        const redirectionUrl = offerData.redirectionUrl ? String(offerData.redirectionUrl).trim() : '';
        const isRedirOptional = packageEnabled || multiEventEnabled;
        if (!isRedirOptional && !redirectionUrl) {
            return res.status(400).json({
                success: false,
                message: '❌ Redirection URL is required.'
            });
        }

        const videoVerificationEnabled = offerData.offerType === 'WatchEarn' && (offerData.videoVerificationEnabled === true || offerData.videoVerificationEnabled === 'true' || offerData.videoVerificationEnabled === 1 || offerData.videoVerificationEnabled === '1');
        const videoVerificationId = offerData.offerType === 'WatchEarn' ? String(offerData.videoVerificationId || '').trim() : '';

        const perUserDailyCap = offerData.offerType === 'WatchEarn' && (offerData.perUserDailyCap !== null && offerData.perUserDailyCap !== undefined && offerData.perUserDailyCap !== '')
            ? Number(offerData.perUserDailyCap) : null;
        if (perUserDailyCap !== null && (Number.isNaN(perUserDailyCap) || perUserDailyCap < 0)) {
            return res.status(400).json({
                success: false,
                message: '❌ Invalid perUserDailyCap. Must be null or a number >= 0.'
            });
        }

        // Build new offer object
        // Calculate total coins from events if present, or daily rewards if dailyRewardEnabled, otherwise use direct payout/coins
        let totalCoins = Number(offerData.coins || payout || 0);
        if (multiEventEnabled && events.length > 0) {
            totalCoins = events.reduce((sum, e) => sum + (Number(e.coins) || 0), 0);
        } else if (dailyRewardEnabled && dailyRewards.length > 0) {
            totalCoins = dailyRewards.reduce((sum, e) => sum + (Number(e.coins || e.payout) || 0), 0);
        }

        const rawPriority = offerData.priority;
        const priority = (rawPriority !== undefined && rawPriority !== null && String(rawPriority).trim() !== '' && !Number.isNaN(Number(rawPriority)) && Number(rawPriority) > 0)
            ? Number(rawPriority)
            : null;

        const productionType = String(offerData.productionType || 'live').trim().toLowerCase() === 'testing' ? 'testing' : 'live';
        let testUserIds = [];
        if (productionType === 'testing') {
            if (Array.isArray(offerData.testUserIds)) {
                testUserIds = offerData.testUserIds.map(u => String(u || '').trim()).filter(Boolean);
            } else if (typeof offerData.testUserIds === 'string') {
                testUserIds = offerData.testUserIds.split(',').map(u => u.trim()).filter(Boolean);
            }
        }

        const newOfferPayload = {
            imagePath: String(offerData.imagePath || '').trim(),
            bannerPath: String(offerData.bannerPath || '').trim(),
            offerId: String(offerData.offerId || '').trim(),
            priority: priority,
            productionType: productionType,
            testUserIds: testUserIds,
            provider: String(offerData.provider || '').trim(),
            offerName: String(offerData.offerName || '').trim(),
            offerDescription: offerDescription,
            offerDisclaimer: offerDisclaimer,
            offerType: String(offerData.offerType || '').trim(),
            offerCategory: String(offerData.offerCategory || '').trim(),
            coins: totalCoins,
            payout: totalCoins,
            redirectionUrl: redirectionUrl,
            packageEnabled: packageEnabled,
            packageName: packageName,
            timerEnabled: timerEnabled,
            timerDuration: timerDuration,
            dailyRewardEnabled: dailyRewardEnabled,
            dailyRewards: dailyRewards,
            videoVerificationEnabled: videoVerificationEnabled,
            videoVerificationId: videoVerificationId,
            perUserDailyCap: perUserDailyCap,
            enabled: !!enabled,
            countries: countries,
            dailyCapLimit: dailyCapLimit,
            lifetimeCapLimit: lifetimeCapLimit,
            trackingTime: trackingTime,
            dailyCapCount: 0,
            postbackCount: 0,
            color: offerData.color,
            watchTutorial: offerData.watchTutorial ? String(offerData.watchTutorial).trim() : '',
            subDescription: offerData.subDescription ? String(offerData.subDescription).trim() : '',
            rating: offerData.rating ? String(offerData.rating).trim() : '',
            downloads: offerData.downloads ? String(offerData.downloads).trim() : '',
            // Multi-event support
            events: multiEventEnabled ? events : [],
            dailyReset: multiEventEnabled ? dailyReset : false,
            isOwnS2S: (offerData.isOwnS2S === true || offerData.isOwnS2S === 'true' || offerData.isOwnS2S === 1 || offerData.isOwnS2S === '1'),
            taskMethod: offerData.taskMethod ? String(offerData.taskMethod).trim() : '',
            screenshotVerificationEnabled: (offerData.screenshotVerificationEnabled === true || offerData.screenshotVerificationEnabled === 'true' || offerData.screenshotVerificationEnabled === '1'),
            screenshotApprovalMode: offerData.screenshotApprovalMode === 'auto' ? 'auto' : 'manual',
            screenshotAutoApproveMinutes: (() => {
                const m = parseInt(offerData.screenshotAutoApproveMinutes, 10);
                return Number.isFinite(m) && m >= 0 ? m : 5;
            })(),
            // Per-task secret key for postback authentication
            secretKey: generateSecretKey(),
            autoConfig: {
                enabled: Boolean(offerData.autoConfig && (offerData.autoConfig.enabled === true || offerData.autoConfig.enabled === 'true')),
                endpointUrl: String(offerData.autoConfig?.endpointUrl || '').trim(),
                appName: String(offerData.autoConfig?.appName || 'gamedost').trim() || 'gamedost',
                apiSecret: String(offerData.autoConfig?.apiSecret || '').trim(),
            },
        };

        // Optional: check required string fields presence
        const requiredStrings = ['imagePath', 'offerId', 'provider', 'offerName', 'offerType', 'offerCategory'];
        for (const key of requiredStrings) {
            if (!newOfferPayload[key] || String(newOfferPayload[key]).trim() === '') {
                return res.status(400).json({
                    success: false,
                    message: `❌ Missing required field: ${key}`
                });
            }
        }

        const newOffer = new DailyTask(newOfferPayload);
        await newOffer.save();
        try {
            await cacheService.delPattern('tasks:*');
            await cacheService.delPattern('tasks:daily:*');
            await cacheService.delPattern('tasks:watchearn:*');
        } catch (_) { }

        // 🔔 Dispatch push notification if task is enabled & (live or testing)
        if (newOffer.enabled && (offerData.sendNotification !== false && offerData.sendNotification !== 'false')) {
            setImmediate(() => {
                dispatchDailyTaskNotification(newOffer).catch(e => console.warn('⚠️ Push error on add task:', e?.message));
            });
        }

        // 🔔 Telegram Group Alert: New Daily Task Added
        try {
            const { sendTelegramAlert } = require('../services/alertService');
            setImmediate(() => {
                sendTelegramAlert('dailyTaskAdded', {
                    offerName: newOffer.offerName,
                    coins: newOffer.coins,
                    category: newOffer.category,
                    offerType: newOffer.offerType,
                    packageName: newOffer.packageName,
                    country: newOffer.country,
                    enabled: newOffer.enabled,
                }).catch(() => {});
            });
        } catch (_) {}

        let finalMsg = '✅ Offer added successfully!';
        if (newOffer.autoConfig?.enabled && multiEventEnabled && events.length > 0) {
            const syncRes = await pushAutoConfig({
                endpointUrl: newOffer.autoConfig.endpointUrl,
                apiSecret: newOffer.autoConfig.apiSecret,
                appName: newOffer.autoConfig.appName,
                offer: newOffer,
                events,
            });
            await DailyTask.updateOne(
                { _id: newOffer._id },
                {
                    $set: {
                        'autoConfig.lastSyncedAt': new Date(),
                        'autoConfig.lastSyncStatus': syncRes.success ? 'success' : 'error',
                        'autoConfig.lastSyncMessage': syncRes.message,
                    }
                }
            );
            finalMsg += syncRes.success ? ` | 🔄 ${syncRes.message}` : ` | ⚠️ ${syncRes.message}`;
        }

        return res.json({
            success: true,
            message: finalMsg
        });
    } catch (err) {
        console.error('🔥 Error saving offer:', err);

        // handle duplicate key error on offerId (E11000)
        if (err && err.code === 11000) {
            const dupKey = err.keyValue ? Object.keys(err.keyValue)[0] : 'offerId';
            return res.status(409).json({
                success: false,
                message: `❌ Duplicate ${dupKey} - an offer with this identifier already exists.`
            });
        }

        return res.status(500).json({
            success: false,
            message: '❌ Failed to add offer. Please try again.'
        });
    }
});

router.get('/manage-daily-task', adminAuth, checkPermission('dailyTasks', 'dailyTasksManage', 'dailyTasksView'), async (req, res) => {
    try {
        await connectMongo();
        res.set('Cache-Control', 'no-store, no-cache, must-revalidate, private');

        // Seed default categories if none exist
        const count = await DailyTaskCategory.countDocuments();
        if (count === 0) {
            const defaults = [
                "Multi Task",
                "Youtube Video",
                "Youtube Shorts",
                "Instagram Reels",
                "Install",
                "Register",
                "Other"
            ];
            await DailyTaskCategory.insertMany(defaults.map(name => ({ name })));
        }

        const [offers, categories, appDataDoc] = await Promise.all([
            DailyTask.find({ offerType: { $ne: 'WatchEarn' } }).sort({ createdAt: -1 }).lean(),
            DailyTaskCategory.find().sort({ name: 1 }).lean(),
            AppData.findOne({ key: 'appData' }).lean()
        ]);
        const dailyTaskTitle = appDataDoc?.config?.dailyTaskTitle || 'Daily Task';

        const isSuper = req.admin.role === 'superadmin';
        const canManageTasks = isSuper || Boolean(req.admin.permissions?.dailyTasks || req.admin.permissions?.dailyTasksManage);
        const isViewOnly = !canManageTasks;

        res.render('daily-task/manage', { 
            offers, 
            categories, 
            dailyTaskTitle, 
            isWatchEarnPage: false, 
            activePage: 'daily-tasks',
            canManageTasks,
            isViewOnly,
            admin: req.admin
        });
    } catch (err) {
        console.error('get manage-daily-task error', err);
        res.render('daily-task/manage', {
            offers: [],
            categories: [],
            dailyTaskTitle: 'Daily Task',
            error: err.message,
            isWatchEarnPage: false,
            activePage: 'daily-tasks'
        });
    }
});

router.get('/manage-watch-earn', adminAuth, checkPermission('watchEarn', 'dailyTasks'), async (req, res) => {
    try {
        await connectMongo();

        const count = await DailyTaskCategory.countDocuments();
        if (count === 0) {
            const defaults = [
                "Multi Task",
                "Youtube Video",
                "Youtube Shorts",
                "Instagram Reels",
                "Install",
                "Register",
                "Other"
            ];
            await DailyTaskCategory.insertMany(defaults.map(name => ({ name })));
        }

        const offers = await DailyTask.find({ offerType: 'WatchEarn' }).sort({ createdAt: -1 }).lean();
        const categories = await DailyTaskCategory.find().sort({ name: 1 }).lean();
        res.render('watch-earn/manage', { offers, categories, isWatchEarnPage: true, activePage: 'watch-earn' });
    } catch (err) {
        console.error('get manage-watch-earn error', err);
        res.render('watch-earn/manage', {
            offers: [],
            categories: [],
            error: err.message,
            isWatchEarnPage: true,
            activePage: 'watch-earn'
        });
    }
});

router.patch('/daily-task/:id', adminAuth, checkPermission('dailyTasks', 'watchEarn'), async (req, res) => {
    try {
        await connectMongo();
        const id = req.params.id;
        const body = req.body || {};

        const updates = {};
        const has = (k) => Object.prototype.hasOwnProperty.call(body, k);

        // --- Standard Fields ---
        if (has('imagePath')) {
            const v = String(body.imagePath || '').trim();
            if (!v) return res.status(400).json({ success: false, message: 'imagePath cannot be empty' });
            updates.imagePath = v;
        }

        // bannerPath (optional, can be empty string)
        if (has('bannerPath')) {
            updates.bannerPath = String(body.bannerPath || '').trim();
        }

        if (has('offerName')) {
            const v = String(body.offerName || '').trim();
            if (!v) return res.status(400).json({ success: false, message: 'offerName cannot be empty' });
            updates.offerName = v;
        }

        if (has('rating')) {
            updates.rating = String(body.rating || '').trim();
        }

        if (has('downloads')) {
            updates.downloads = String(body.downloads || '').trim();
        }

        if (has('screenshotVerificationEnabled')) {
            updates.screenshotVerificationEnabled = (body.screenshotVerificationEnabled === true || body.screenshotVerificationEnabled === 'true' || body.screenshotVerificationEnabled === '1');
        }

        if (has('screenshotApprovalMode')) {
            updates.screenshotApprovalMode = body.screenshotApprovalMode === 'auto' ? 'auto' : 'manual';
        }

        if (has('screenshotAutoApproveMinutes')) {
            const m = parseInt(body.screenshotAutoApproveMinutes, 10);
            updates.screenshotAutoApproveMinutes = Number.isFinite(m) && m >= 0 ? m : 5;
        }

        if (has('color')) {
            updates.color = String(body.color || '').trim();
        }

        if (has('offerDescription')) {

            let desc = body.offerDescription;

            // Normalize: string OR array → array
            if (Array.isArray(desc)) {
                desc = desc.map(d => String(d).trim()).filter(Boolean);
            } else if (typeof desc === 'string') {
                desc = desc
                    .split(',')
                    .map(d => d.trim())
                    .filter(Boolean);
            } else {
                desc = [];
            }

            if (!desc.length) {
                return res.status(400).json({
                    success: false,
                    message: 'Description must contain at least one step'
                });
            }

            updates.offerDescription = desc;
        }

        if (has('offerDisclaimer')) {
            let disclaimer = body.offerDisclaimer;
            if (Array.isArray(disclaimer)) {
                disclaimer = disclaimer.map(d => String(d).trim()).filter(Boolean);
            } else if (typeof disclaimer === 'string') {
                disclaimer = disclaimer
                    .split(',')
                    .map(d => d.trim())
                    .filter(Boolean);
            } else {
                disclaimer = [];
            }
            updates.offerDisclaimer = disclaimer;
        }

        if (has('offerCategory')) {
            const cat = String(body.offerCategory || '').trim();
            if (!cat) return res.status(400).json({ success: false, message: 'offerCategory cannot be empty' });
            updates.offerCategory = cat;
        }

        if (has('payout')) {
            const p = Number(body.payout);
            if (Number.isNaN(p) || p < 0) return res.status(400).json({ success: false, message: 'payout must be a non-negative number' });
            updates.payout = p;
        }

        if (has('trackingTime')) {
            const t = Number(body.trackingTime);
            if (Number.isNaN(t) || t < 0) return res.status(400).json({ success: false, message: 'trackingTime must be a non-negative number' });
            updates.trackingTime = t;
        }

        if (has('redirectionUrl')) {
            updates.redirectionUrl = String(body.redirectionUrl || '').trim();
        }

        if (has('priority')) {
            const rawP = body.priority;
            updates.priority = (rawP !== undefined && rawP !== null && String(rawP).trim() !== '' && !Number.isNaN(Number(rawP)) && Number(rawP) > 0)
                ? Number(rawP)
                : null;
        }

        if (has('packageEnabled')) {
            updates.packageEnabled = (body.packageEnabled === true || body.packageEnabled === 'true' || body.packageEnabled === '1');
        }

        if (has('packageName')) {
            updates.packageName = String(body.packageName || '').trim();
        }

        if (has('timerEnabled')) {
            updates.timerEnabled = (body.timerEnabled === true || body.timerEnabled === 'true' || body.timerEnabled === '1');
        }

        if (has('timerDuration')) {
            const td = Number(body.timerDuration);
            if (Number.isNaN(td) || td < 0) return res.status(400).json({ success: false, message: 'timerDuration must be a non-negative number' });
            updates.timerDuration = td;
        }

        if (has('dailyRewardEnabled')) {
            updates.dailyRewardEnabled = (body.dailyRewardEnabled === true || body.dailyRewardEnabled === 'true' || body.dailyRewardEnabled === '1');
        }

        if (has('watchTutorial')) {
            updates.watchTutorial = String(body.watchTutorial || '').trim();
        }

        if (has('subDescription')) {
            updates.subDescription = String(body.subDescription || '').trim();
        }

        if (has('videoVerificationEnabled')) {
            updates.videoVerificationEnabled = (body.videoVerificationEnabled === true || body.videoVerificationEnabled === 'true' || body.videoVerificationEnabled === '1');
        }

        if (has('videoVerificationId')) {
            updates.videoVerificationId = String(body.videoVerificationId || '').trim();
        }

        if (has('perUserDailyCap')) {
            if (body.perUserDailyCap === null || body.perUserDailyCap === '') {
                updates.perUserDailyCap = null;
            } else {
                const p = Number(body.perUserDailyCap);
                if (Number.isNaN(p) || p < 0) return res.status(400).json({ success: false, message: 'perUserDailyCap must be a non-negative number' });
                updates.perUserDailyCap = p;
            }
        }

        if (has('dailyRewards')) {
            let dailyRewards = [];
            if (Array.isArray(body.dailyRewards)) {
                dailyRewards = body.dailyRewards.map((step, index) => {
                    const day = Number(step.day) || (index + 1);
                    const duration = Number(step.timerDuration) || 0;
                    const coins = Number(step.coins) || 0;
                    const payout = coins / 100;
                    return { day, timerDuration: duration, coins, payout };
                });
            }
            updates.dailyRewards = dailyRewards;
        }

        // Validate final combined state
        const currentTask = await DailyTask.findById(id).lean();
        if (!currentTask) {
            return res.status(404).json({ success: false, message: 'Daily task not found' });
        }

        const finalPackageEnabled = has('packageEnabled') ? updates.packageEnabled : currentTask.packageEnabled;
        const finalPackageName = has('packageName') ? updates.packageName : currentTask.packageName;
        const finalTimerEnabled = has('timerEnabled') ? updates.timerEnabled : currentTask.timerEnabled;
        const finalDailyRewardEnabled = has('dailyRewardEnabled') ? updates.dailyRewardEnabled : currentTask.dailyRewardEnabled;
        const finalDailyRewards = has('dailyRewards') ? updates.dailyRewards : (currentTask.dailyRewards || []);

        let finalTimerDuration = has('timerDuration') ? updates.timerDuration : currentTask.timerDuration;
        if (finalTimerEnabled && finalDailyRewardEnabled) {
            updates.timerDuration = 0;
            finalTimerDuration = 0;
        }

        const finalMultiEventEnabled = has('multiEventEnabled') ? (body.multiEventEnabled === true || body.multiEventEnabled === 'true' || body.multiEventEnabled === '1') : (Array.isArray(currentTask.events) && currentTask.events.length > 0);
        const finalRedirectionUrl = has('redirectionUrl') ? updates.redirectionUrl : currentTask.redirectionUrl;

        if (finalPackageEnabled && (!finalPackageName || finalPackageName.trim() === '')) {
            return res.status(400).json({ success: false, message: 'Package Name / App Package ID is required when Package verification is ON.' });
        }
        if (finalTimerEnabled && !finalDailyRewardEnabled && (Number.isNaN(finalTimerDuration) || finalTimerDuration <= 0)) {
            return res.status(400).json({ success: false, message: 'Timer Duration must be a positive number when Timer is ON.' });
        }
        if (finalTimerEnabled && finalDailyRewardEnabled) {
            if (finalDailyRewards.length === 0) {
                return res.status(400).json({ success: false, message: '❌ Please add at least one step for Daily Reward Mode.' });
            }
            for (const r of finalDailyRewards) {
                if (r.timerDuration <= 0 || r.coins <= 0) {
                    return res.status(400).json({ success: false, message: '❌ Duration and Coins for all Daily Steps must be greater than zero.' });
                }
            }
        }

        const isRedirOptional = finalPackageEnabled || finalMultiEventEnabled;
        if (!isRedirOptional && (!finalRedirectionUrl || finalRedirectionUrl.trim() === '')) {
            return res.status(400).json({ success: false, message: 'Redirection URL is required.' });
        }

        // --- Caps (Daily & Lifetime) ---
        if (has('dailyCapLimit')) {
            if (body.dailyCapLimit === null || body.dailyCapLimit === '') {
                updates.dailyCapLimit = null;
            } else {
                const d = Number(body.dailyCapLimit);
                if (Number.isNaN(d) || d < 0) return res.status(400).json({ success: false, message: 'dailyCapLimit must be a non-negative number' });
                updates.dailyCapLimit = d;
            }
        }

        if (has('lifetimeCapLimit')) {
            if (body.lifetimeCapLimit === null || body.lifetimeCapLimit === '') {
                updates.lifetimeCapLimit = null;
            } else {
                const l = Number(body.lifetimeCapLimit);
                if (Number.isNaN(l) || l < 0) return res.status(400).json({ success: false, message: 'lifetimeCapLimit must be a non-negative number' });
                updates.lifetimeCapLimit = l;
            }
        }

        // --- Status & Priority ---
        if (has('enabled')) {
            updates.enabled = (body.enabled === true || body.enabled === 'true' || body.enabled === '1');
        }

        if (has('prioritized')) {
            updates.prioritized = (body.prioritized === true || body.prioritized === 'true' || body.prioritized === '1');
        }

        if (has('rating')) {
            updates.rating = String(body.rating || '').trim();
        }
        if (has('downloads')) {
            updates.downloads = String(body.downloads || '').trim();
        }

        if (has('productionType')) {
            updates.productionType = String(body.productionType || 'live').trim().toLowerCase() === 'testing' ? 'testing' : 'live';
        }

        if (has('testUserIds')) {
            let testUserIds = [];
            if (Array.isArray(body.testUserIds)) {
                testUserIds = body.testUserIds.map(u => String(u || '').trim()).filter(Boolean);
            } else if (typeof body.testUserIds === 'string') {
                testUserIds = body.testUserIds.split(',').map(u => u.trim()).filter(Boolean);
            }
            updates.testUserIds = testUserIds;
        }

        // --- Multi-event support ---
        if (has('dailyReset')) {
            updates.dailyReset = (body.dailyReset === true || body.dailyReset === 'true' || body.dailyReset === '1');
        }

        if (has('isOwnS2S')) {
            updates.isOwnS2S = (body.isOwnS2S === true || body.isOwnS2S === 'true' || body.isOwnS2S === '1');
        }

        if (has('taskMethod')) {
            updates.taskMethod = String(body.taskMethod || '').trim();
        }

        if (has('autoConfig') && body.autoConfig && typeof body.autoConfig === 'object') {
            updates.autoConfig = {
                enabled: (body.autoConfig.enabled === true || body.autoConfig.enabled === 'true'),
                endpointUrl: String(body.autoConfig.endpointUrl || '').trim(),
                appName: String(body.autoConfig.appName || 'gamedost').trim() || 'gamedost',
                apiSecret: String(body.autoConfig.apiSecret || '').trim() || String(currentTask.autoConfig?.apiSecret || ''),
                lastSyncedAt: currentTask.autoConfig?.lastSyncedAt || null,
                lastSyncStatus: currentTask.autoConfig?.lastSyncStatus || '',
                lastSyncMessage: currentTask.autoConfig?.lastSyncMessage || '',
            };
        }

        // --- Secret Key update/regenerate ---
        if (has('regenerateSecret') && body.regenerateSecret === true) {
            updates.secretKey = generateSecretKey();
        } else if (has('secretKey') && body.secretKey && body.secretKey.trim() !== '') {
            updates.secretKey = String(body.secretKey).trim();
        }

        if (has('events')) {
            let events = [];
            if (Array.isArray(body.events)) {
                events = body.events.map((e, index) => {
                    const eventId = e.eventId || `event_${index + 1}`;
                    const coins = Number(e.coins) || Number(e.payout) || 0;
                    const minGapSeconds = Math.max(0, Number(e.minGapSeconds) || 0);
                    const prerequisiteEventId = String(e.prerequisiteEventId || '').trim();
                    return {
                        eventId: String(eventId).trim(),
                        name: String(e.name || `Event ${index + 1}`).trim(),
                        label: String(e.label || '').trim(),
                        coins: coins,
                        payout: coins,
                        minGapSeconds: minGapSeconds,
                        prerequisiteEventId: prerequisiteEventId,
                    };
                }).filter(e => e.coins > 0);
            }
            updates.events = events;
        }

        // Recalculate total coins/payout from events or daily rewards, or fallback to body.payout if directly updated
        const finalEvents = has('events') ? updates.events : (currentTask.events || []);
        if (finalMultiEventEnabled && finalEvents.length > 0) {
            const sumCoins = finalEvents.reduce((sum, e) => sum + (Number(e.coins) || 0), 0);
            updates.coins = sumCoins;
            updates.payout = sumCoins;
        } else if (finalDailyRewardEnabled && finalDailyRewards.length > 0) {
            const sumCoins = finalDailyRewards.reduce((sum, e) => sum + (Number(e.coins || e.payout) || 0), 0);
            updates.coins = sumCoins;
            updates.payout = sumCoins;
        } else if (has('payout') || has('coins')) {
            const val = Number(body.coins || body.payout || 0);
            updates.coins = val;
            updates.payout = val;
        }

        if (Object.keys(updates).length === 0) {
            return res.status(400).json({
                success: false,
                message: 'No valid fields to update'
            });
        }

        // --- Mongoose Fix: Using returnDocument instead of new ---
        const updated = await DailyTask.findByIdAndUpdate(
            id,
            { $set: updates },
            {
                returnDocument: 'after',
                runValidators: false
            }
        ).lean().exec();

        if (!updated) {
            return res.status(404).json({
                success: false,
                message: 'Offer not found'
            });
        }

        try {
            await Promise.all([
                cacheService.delPattern('tasks:*'),
                cacheService.delPattern('tasks:daily:*'),
                cacheService.delPattern('tasks:watchearn:*')
            ]);
        } catch (_) { }

        // 🔔 Dispatch push notification if task was just made live (or testing mode, or force notified)
        const wasLive = (currentTask.productionType === 'live') && currentTask.enabled;
        const isNowLive = (updated.productionType === 'live') && updated.enabled;
        const isTestMode = (updated.productionType === 'testing') && updated.enabled;
        const forceNotify = (body.sendNotification === true || body.sendNotification === 'true');

        if (isNowLive && (!wasLive || forceNotify)) {
            setImmediate(() => {
                dispatchDailyTaskNotification(updated).catch(e => console.warn('⚠️ Push error on live task update:', e?.message));
            });
        } else if (isTestMode && (!currentTask.enabled || currentTask.productionType !== 'testing' || forceNotify)) {
            setImmediate(() => {
                dispatchDailyTaskNotification(updated).catch(e => console.warn('⚠️ Push error on test task update:', e?.message));
            });
        }

        let updateMsg = 'Offer updated successfully';
        if (updated.autoConfig?.enabled && finalMultiEventEnabled && finalEvents.length > 0) {
            const syncRes = await pushAutoConfig({
                endpointUrl: updated.autoConfig.endpointUrl,
                apiSecret: updated.autoConfig.apiSecret,
                appName: updated.autoConfig.appName,
                offer: updated,
                events: finalEvents,
            });
            await DailyTask.updateOne(
                { _id: updated._id },
                {
                    $set: {
                        'autoConfig.lastSyncedAt': new Date(),
                        'autoConfig.lastSyncStatus': syncRes.success ? 'success' : 'error',
                        'autoConfig.lastSyncMessage': syncRes.message,
                    }
                }
            );
            updateMsg += syncRes.success ? ` | 🔄 ${syncRes.message}` : ` | ⚠️ ${syncRes.message}`;
        }

        return res.json({
            success: true,
            message: updateMsg,
            offer: updated
        });
    } catch (err) {
        console.error('🔥 Error updating daily task:', err);
        return res.status(500).json({
            success: false,
            message: 'Internal server error'
        });
    }
});

router.delete('/daily-task/:id', adminAuth, checkPermission('dailyTasks', 'watchEarn'), async (req, res) => {
    try {
        await connectMongo();

        const task = await DailyTask.findById(req.params.id).lean().exec();
        if (!task) {
            return res.status(404).json({
                success: false,
                message: 'Daily task not found',
            });
        }

        const cleanOfferId = String(task.offerId || '').trim();
        // 1. Delete the DailyTask document FIRST so UI updates immediately
        await DailyTask.findByIdAndDelete(req.params.id);

        // 2. Clear caches immediately
        try {
            await cacheService.delPattern('tasks:*');
            await cacheService.delPattern('tasks:daily:*');
            await cacheService.delPattern('tasks:watchearn:*');
        } catch (_) { }

        // 3. Clean up DailyTaskProof records and screenshot files asynchronously in background
        if (cleanOfferId) {
            setImmediate(async () => {
                try {
                    const fs = require('fs');
                    const path = require('path');
                    const uploadBaseDir = path.join(__dirname, '../public');

                    const proofs = await DailyTaskProof.find({ offerId: cleanOfferId }).lean();
                    for (const proof of proofs) {
                        const img = proof.imageUrl;
                        if (img && typeof img === 'string') {
                            if (img.startsWith('/uploads/') || img.startsWith('uploads/')) {
                                const cleanPath = img.startsWith('/') ? img.slice(1) : img;
                                const absPath = path.join(uploadBaseDir, cleanPath);
                                try {
                                    if (fs.existsSync(absPath)) {
                                        fs.unlinkSync(absPath);
                                    }
                                } catch (e) {
                                    console.warn('⚠️ Could not unlink daily task screenshot:', absPath, e.message);
                                }
                            }
                        }
                    }
                    await DailyTaskProof.deleteMany({ offerId: cleanOfferId });
                } catch (bgErr) {
                    console.error('Background cleanup error for offerId:', cleanOfferId, bgErr);
                }
            });
        }

        return res.json({
            success: true,
            message: 'Daily task deleted successfully.'
        });
    } catch (err) {
        console.error('🔥 Error deleting daily task:', err);
        return res.status(500).json({
            success: false,
            message: 'Internal server error',
        });
    }
});

router.get('/admin/screenshot-proofs', adminAuth, checkPermission('dailyTasks', 'watchEarn', 'superOffer'), async (req, res) => {
    try {
        await connectMongo();
        res.set('Cache-Control', 'no-store, no-cache, must-revalidate, private');
        const status = req.query.status || 'pending';
        const offerId = req.query.offerId;
        const searchUserId = String(req.query.userId || '').trim();
        const start = req.query.start;
        const end = req.query.end;

        const page = Math.max(1, parseInt(req.query.page, 10) || 1);
        const limit = Math.min(100, Math.max(1, parseInt(req.query.limit, 10) || 100));

        const query = {};
        if (status !== 'all') query.status = status;
        const cleanOfferId = String(offerId || '').trim();
        if (!cleanOfferId) {
            return res.json({ success: true, proofs: [], totalCount: 0, page: 1, limit, totalPages: 1 });
        }
        query.offerId = cleanOfferId;
        if (searchUserId) query.userId = { $regex: searchUserId, $options: 'i' };

        if (start && end) {
            const startDate = new Date(`${String(start).trim()}T00:00:00.000+05:30`);
            const endDate = new Date(`${String(end).trim()}T23:59:59.999+05:30`);
            if (!Number.isNaN(startDate.getTime()) && !Number.isNaN(endDate.getTime())) {
                query.createdAt = { $gte: startDate, $lte: endDate };
            }
        }

        const totalCount = await DailyTaskProof.countDocuments(query);
        const totalPages = Math.max(1, Math.ceil(totalCount / limit));
        const effectivePage = Math.min(page, totalPages);
        const proofs = totalCount > 0
            ? await DailyTaskProof.find(query)
                .sort({ createdAt: -1 })
                .skip((effectivePage - 1) * limit)
                .limit(limit)
                .lean()
            : [];

        return res.json({ success: true, proofs, totalCount, page: effectivePage, limit, totalPages });
    } catch (err) {
        console.error('🔥 Error fetching screenshot proofs:', err);
        return res.status(500).json({ success: false, message: 'Server error' });
    }
});

router.get('/admin/task-completed-conversions', adminAuth, checkPermission('dailyTasks', 'watchEarn'), async (req, res) => {
    try {
        await connectMongo();
        res.set('Cache-Control', 'no-store, no-cache, must-revalidate, private');
        const offerId = req.query.offerId;
        const searchUserId = String(req.query.userId || '').trim();
        const start = req.query.start;
        const end = req.query.end;

        const page = Math.max(1, parseInt(req.query.page, 10) || 1);
        const limit = Math.min(100, Math.max(1, parseInt(req.query.limit, 10) || 100));

        const cleanOfferId = String(offerId || '').trim();
        if (!cleanOfferId) {
            return res.json({ success: true, logs: [], totalCount: 0, page: 1, limit, totalPages: 1 });
        }

        const query = { offerId: cleanOfferId };
        if (searchUserId) query.userId = { $regex: searchUserId, $options: 'i' };

        if (start && end) {
            const startDate = new Date(`${String(start).trim()}T00:00:00.000+05:30`);
            const endDate = new Date(`${String(end).trim()}T23:59:59.999+05:30`);
            if (!Number.isNaN(startDate.getTime()) && !Number.isNaN(endDate.getTime())) {
                query.createdAt = { $gte: startDate, $lte: endDate };
            }
        }

        const totalCount = await PostbackLogs.countDocuments(query);
        const totalPages = Math.max(1, Math.ceil(totalCount / limit));
        const effectivePage = Math.min(page, totalPages);
        const logs = totalCount > 0
            ? await PostbackLogs.find(query)
                .sort({ createdAt: -1 })
                .skip((effectivePage - 1) * limit)
                .limit(limit)
                .lean()
            : [];

        return res.json({ success: true, logs, totalCount, page: effectivePage, limit, totalPages });
    } catch (err) {
        console.error('🔥 Error fetching task completed conversions:', err);
        return res.status(500).json({ success: false, message: 'Server error' });
    }
});

// DELETE ALL SCREENSHOTS FOR A SPECIFIC DAILY TASK (FREE DISK SPACE WITHOUT TOUCHING CONVERSIONS/REWARDS)
router.post('/admin/daily-task/delete-screenshots', adminAuth, checkPermission('dailyTasks', 'watchEarn'), async (req, res) => {
    try {
        await connectMongo();
        const { offerId } = req.body;
        const cleanOfferId = String(offerId || '').trim();
        if (!cleanOfferId) {
            return res.status(400).json({ success: false, message: 'Offer ID is required' });
        }

        const fs = require('fs');
        const path = require('path');
        const uploadBaseDir = path.join(__dirname, '../public');

        // Find all DailyTaskProof for this offer with an image
        const proofs = await DailyTaskProof.find({
            offerId: cleanOfferId,
            imageUrl: { $nin: ['', null] }
        }).lean();

        let freedFiles = 0;
        for (const proof of proofs) {
            const img = proof.imageUrl;
            if (img && typeof img === 'string') {
                if (img.startsWith('/uploads/') || img.startsWith('uploads/')) {
                    const cleanPath = img.startsWith('/') ? img.slice(1) : img;
                    const absPath = path.join(uploadBaseDir, cleanPath);
                    try {
                        if (fs.existsSync(absPath)) {
                            fs.unlinkSync(absPath);
                            freedFiles++;
                        }
                    } catch (e) {
                        console.warn('⚠️ Could not unlink daily task screenshot:', absPath, e.message);
                    }
                }
            }
        }

        // Clear imageUrl in DailyTaskProof records so image links are blanked out
        const updateRes = await DailyTaskProof.updateMany(
            { offerId: cleanOfferId },
            { $set: { imageUrl: '' } }
        );

        return res.json({
            success: true,
            message: `Successfully deleted ${freedFiles} screenshot files from server disk for offer "${cleanOfferId}". Completed conversions and user coins remain 100% safe.`,
            freedFiles,
            modifiedCount: updateRes.modifiedCount
        });
    } catch (err) {
        console.error('🔥 Error deleting daily task screenshots:', err);
        return res.status(500).json({ success: false, message: 'Server error: ' + err.message });
    }
});

router.post('/admin/approve-task-screenshot/:id', adminAuth, checkPermission('dailyTasks', 'watchEarn', 'superOffer'), async (req, res) => {
    try {
        await connectMongo();
        const proofId = req.params.id;
        const proof = await DailyTaskProof.findById(proofId);
        if (!proof) return res.status(404).json({ success: false, message: 'Proof not found' });

        if (proof.status === 'approved') {
            return res.json({ success: true, message: 'Task proof is already approved.' });
        }

        // Fallback coins lookup from DailyTask if proof.coins is 0
        let rewardCoins = Number(proof.coins) || 0;
        if (!rewardCoins) {
            const task = await DailyTask.findOne({ offerId: proof.offerId }).lean();
            if (task) {
                rewardCoins = Number(task.coins) || Number(task.payout) || 0;
            }
        }

        // Mark ONLY this proof as approved
        proof.status = 'approved';
        proof.coins = rewardCoins;
        proof.reviewedAt = new Date();
        proof.reviewedBy = req.admin?.username || 'admin';
        await proof.save();

        // Clean up any duplicate pending proofs ONLY for this exact user and offer
        if (proof.userId && proof.offerId) {
            await DailyTaskProof.deleteMany({
                _id: { $ne: proof._id },
                userId: proof.userId,
                offerId: proof.offerId,
                status: 'pending'
            }).catch(() => {});
        }

        const User = require('../admin/models/user');
        const formattedAppName = (proof.appName || 'gamedost').toLowerCase().replace(/\s/g, '');

        if (rewardCoins > 0) {
            // Credit user wallet balance ($inc coins and totalCoins)
            await User.findOneAndUpdate(
                { $or: [{ userId: proof.userId }, { userId: String(proof.userId).trim() }, ...(proof.userEmail ? [{ email: proof.userEmail }] : [])] },
                { $inc: { coins: rewardCoins, totalCoins: rewardCoins } },
                { new: true }
            );
        }

        // Check if PostbackLogs entry already exists for this proof
        const existingLog = await PostbackLogs.findOne({
            appName: formattedAppName,
            userId: proof.userId,
            offerId: proof.offerId
        });

        let isNewConversion = false;
        if (!existingLog) {
            // Create PostbackLogs record with lowercased formatted appName so mobile app identifies task as COMPLETED!
            await PostbackLogs.create({
                appName: formattedAppName,
                userId: proof.userId,
                txnId: `proof_${proof._id}_${Date.now()}`,
                offerId: proof.offerId,
                eventId: proof.eventId || '',
                coins: rewardCoins,
                payout: rewardCoins,
                responseStatus: 200,
                payload: { source: 'ADMIN_SCREENSHOT_APPROVAL', proofId: String(proof._id) },
                userEmail: proof.userEmail || '',
                completedAt: new Date(),
            });
            isNewConversion = true;
            await DailyTask.updateOne(
                { offerId: proof.offerId },
                { $inc: { postbackCount: 1, dailyCapCount: 1 } }
            ).catch(() => {});
        }

        // Log Reward History
        if (rewardCoins > 0) {
            try {
                const RewardHistory = require('../admin/models/rewardHistory');
                await RewardHistory.create({
                    appName: formattedAppName,
                    userId: proof.userId,
                    provider: proof.offerName ? `Daily Task (${proof.offerName})` : 'Daily Task',
                    coins: rewardCoins,
                    gems: 0,
                    rewardType: 'coin',
                    orderId: `DTP_${proof._id}_${Date.now()}`,
                    offerId: proof.offerId,
                    eventId: proof.eventId || null,
                    reason: 'Screenshot verification approved by admin',
                });
            } catch (_) { }
        }

        // Send Push Notification
        try {
            const { sendNotificationViaApi } = require('../admin/middlewares/send-notification-api');
            if (typeof sendNotificationViaApi === 'function') {
                await sendNotificationViaApi({
                    title: 'Offer Reward Credited!',
                    body: `Your verification for "${proof.offerName || 'Daily Task'}" was approved! ${rewardCoins} coins credited to your wallet.`,
                    userId: proof.userId
                });
            }
        } catch (pushErr) {
            console.error('⚠️ Push notification error approving proof:', pushErr.message);
        }

        return res.json({ success: true, newConversionsCount: isNewConversion ? 1 : 0, message: `Task proof approved & ${rewardCoins} coins credited successfully!` });
    } catch (err) {
        console.error('🔥 Error approving screenshot proof:', err);
        return res.status(500).json({ success: false, message: 'Server error' });
    }
});

router.post('/admin/reject-task-screenshot/:id', adminAuth, checkPermission('dailyTasks', 'watchEarn', 'superOffer'), async (req, res) => {
    try {
        await connectMongo();
        const proofId = req.params.id;
        const reason = req.body?.reason || 'Invalid proof submission';
        const mode = req.body?.mode || 'normal'; // 'normal' (allow re-upload) or 'final' (mark completed with 0 coins)

        const proof = await DailyTaskProof.findById(proofId);
        if (!proof) return res.status(404).json({ success: false, message: 'Proof not found' });

        const isFinal = mode === 'final';
        proof.status = isFinal ? 'rejected_final' : 'rejected';
        proof.rejectionReason = reason;
        proof.reviewedAt = new Date();
        proof.reviewedBy = req.admin?.username || 'admin';
        await proof.save();

        // Clean up any duplicate pending proofs ONLY for this exact user and offer
        if (proof.userId && proof.offerId) {
            await DailyTaskProof.deleteMany({
                _id: { $ne: proof._id },
                userId: proof.userId,
                offerId: proof.offerId,
                status: 'pending'
            }).catch(() => {});
        }

        const formattedAppName = (proof.appName || 'gamedost').toLowerCase().replace(/\s/g, '');

        if (isFinal) {
            // Create PostbackLogs entry with 0 coins so task is marked COMPLETED on app side without rewarding coins
            const existingLog = await PostbackLogs.findOne({
                appName: formattedAppName,
                userId: proof.userId,
                offerId: proof.offerId
            });

            if (!existingLog) {
                await PostbackLogs.create({
                    appName: formattedAppName,
                    userId: proof.userId,
                    txnId: `proof_reject_${proof._id}_${Date.now()}`,
                    offerId: proof.offerId,
                    eventId: proof.eventId || '',
                    coins: 0,
                    payout: 0,
                    responseStatus: 200,
                    payload: { source: 'ADMIN_PROOF_REJECT_FINAL', proofId: String(proof._id), reason: reason, status: 'rejected_final' },
                    userEmail: proof.userEmail || '',
                    completedAt: new Date(),
                });
            }
        }

        // Send Push Notification
        try {
            const { sendNotificationViaApi } = require('../admin/middlewares/send-notification-api');
            if (typeof sendNotificationViaApi === 'function') {
                await sendNotificationViaApi({
                    title: isFinal ? 'Offer Verification Rejected' : 'Offer Proof Needs Re-upload',
                    body: isFinal
                        ? `Your verification for "${proof.offerName || 'Daily Task'}" was permanently rejected. Reason: ${reason}`
                        : `Your verification for "${proof.offerName || 'Daily Task'}" was rejected. Reason: ${reason}. Please submit a valid proof.`,
                    userId: proof.userId
                });
            }
        } catch (pushErr) {
            console.error('⚠️ Push notification error rejecting proof:', pushErr.message);
        }

        return res.json({
            success: true,
            message: isFinal ? 'Task marked as permanently rejected (0 Coins).' : 'Proof rejected (User allowed to re-upload).'
        });
    } catch (err) {
        console.error('🔥 Error rejecting screenshot proof:', err);
        return res.status(500).json({ success: false, message: 'Server error' });
    }
});

router.post('/admin/bulk-approve-task-screenshots', adminAuth, checkPermission('dailyTasks', 'watchEarn', 'superOffer'), async (req, res) => {
    try {
        await connectMongo();
        const rawIds = Array.isArray(req.body?.proofIds) ? req.body.proofIds : [];
        const cleanOfferId = String(req.body?.offerId || '').trim();
        const proofIds = rawIds.map(id => String(id || '').trim()).filter(Boolean);
        const approveAll = req.body?.approveAll === true || req.body?.approveAll === 'true';

        if (!cleanOfferId || (!approveAll && !proofIds.length)) {
            return res.status(400).json({ success: false, message: 'No pending proofs selected for approval.' });
        }

        const proofsQuery = { offerId: cleanOfferId, status: 'pending' };
        if (!approveAll) {
            proofsQuery._id = { $in: proofIds };
        }

        const proofs = await DailyTaskProof.find(proofsQuery);

        if (!proofs.length) {
            return res.json({ success: true, approvedCount: 0, message: 'No pending proofs left to approve.' });
        }

        const task = await DailyTask.findOne({ offerId: cleanOfferId }).lean();
        const fallbackCoins = task ? (Number(task.coins) || Number(task.payout) || 0) : 0;

        const User = require('../admin/models/user');
        const RewardHistory = require('../admin/models/rewardHistory');
        const reviewer = req.admin?.username || 'admin';
        const seenUserEvent = new Set();
        const pushQueue = [];
        let approvedCount = 0;
        let newConversionsCount = 0;
        let totalCoinsCredited = 0;

        for (const proof of proofs) {
            const dedupKey = `${proof.userId}::${proof.offerId}::${proof.eventId || ''}`;
            if (seenUserEvent.has(dedupKey)) {
                await DailyTaskProof.deleteOne({ _id: proof._id, status: 'pending' }).catch(() => {});
                continue;
            }
            seenUserEvent.add(dedupKey);

            const rewardCoins = (Number(proof.coins) || 0) || fallbackCoins;
            proof.status = 'approved';
            proof.coins = rewardCoins;
            proof.reviewedAt = new Date();
            proof.reviewedBy = reviewer;
            await proof.save();

            if (proof.userId && proof.offerId) {
                await DailyTaskProof.deleteMany({
                    _id: { $ne: proof._id },
                    userId: proof.userId,
                    offerId: proof.offerId,
                    status: 'pending'
                }).catch(() => {});
            }

            const formattedAppName = (proof.appName || 'gamedost').toLowerCase().replace(/\s/g, '');

            if (rewardCoins > 0) {
                await User.findOneAndUpdate(
                    { $or: [{ userId: proof.userId }, { userId: String(proof.userId).trim() }, ...(proof.userEmail ? [{ email: proof.userEmail }] : [])] },
                    { $inc: { coins: rewardCoins, totalCoins: rewardCoins } },
                    { new: true }
                );
            }

            const existingLog = await PostbackLogs.findOne({
                appName: formattedAppName,
                userId: proof.userId,
                offerId: proof.offerId
            });

            if (!existingLog) {
                await PostbackLogs.create({
                    appName: formattedAppName,
                    userId: proof.userId,
                    txnId: `proof_${proof._id}_${Date.now()}`,
                    offerId: proof.offerId,
                    eventId: proof.eventId || '',
                    coins: rewardCoins,
                    payout: rewardCoins,
                    responseStatus: 200,
                    payload: { source: 'ADMIN_SCREENSHOT_BULK_APPROVAL', proofId: String(proof._id) },
                    userEmail: proof.userEmail || '',
                    completedAt: new Date(),
                });
                newConversionsCount++;
            }

            if (rewardCoins > 0) {
                try {
                    await RewardHistory.create({
                        appName: formattedAppName,
                        userId: proof.userId,
                        provider: proof.offerName ? `Daily Task (${proof.offerName})` : 'Daily Task',
                        coins: rewardCoins,
                        gems: 0,
                        rewardType: 'coin',
                        orderId: `DTP_${proof._id}_${Date.now()}`,
                        offerId: proof.offerId,
                        eventId: proof.eventId || null,
                        reason: 'Screenshot verification approved by admin',
                    });
                } catch (_) { }
            }

            approvedCount++;
            totalCoinsCredited += rewardCoins;
            pushQueue.push({
                userId: proof.userId,
                offerName: proof.offerName || 'Daily Task',
                rewardCoins
            });
        }

        if (newConversionsCount > 0) {
            await DailyTask.updateOne(
                { offerId: cleanOfferId },
                { $inc: { postbackCount: newConversionsCount, dailyCapCount: newConversionsCount } }
            ).catch(() => {});
        }

        setImmediate(async () => {
            try {
                const { sendNotificationViaApi } = require('../admin/middlewares/send-notification-api');
                if (typeof sendNotificationViaApi === 'function') {
                    for (const item of pushQueue) {
                        await sendNotificationViaApi({
                            title: 'Offer Reward Credited!',
                            body: `Your verification for "${item.offerName}" was approved! ${item.rewardCoins} coins credited to your wallet.`,
                            userId: item.userId
                        }).catch(() => {});
                    }
                }
            } catch (_) { }
        });

        return res.json({
            success: true,
            approvedCount,
            newConversionsCount,
            totalCoinsCredited,
            message: `${approvedCount} proof(s) approved & ${totalCoinsCredited} total coins credited!`
        });
    } catch (err) {
        console.error('🔥 Error bulk approving task screenshot proofs:', err);
        return res.status(500).json({ success: false, message: 'Server error' });
    }
});

router.post('/admin/bulk-reject-task-screenshots', adminAuth, checkPermission('dailyTasks', 'watchEarn', 'superOffer'), async (req, res) => {
    try {
        await connectMongo();
        const rawIds = Array.isArray(req.body?.proofIds) ? req.body.proofIds : [];
        const cleanOfferId = String(req.body?.offerId || '').trim();
        const reason = String(req.body?.reason || 'Invalid proof submission').trim() || 'Invalid proof submission';
        const mode = req.body?.mode || 'normal';
        const isFinal = mode === 'final';
        const proofIds = rawIds.map(id => String(id || '').trim()).filter(Boolean);
        const rejectAll = req.body?.rejectAll === true || req.body?.rejectAll === 'true';

        if (!cleanOfferId || (!rejectAll && !proofIds.length)) {
            return res.status(400).json({ success: false, message: 'No pending proofs selected for rejection.' });
        }

        const proofsQuery = { offerId: cleanOfferId, status: 'pending' };
        if (!rejectAll) {
            proofsQuery._id = { $in: proofIds };
        }

        const proofs = await DailyTaskProof.find(proofsQuery);

        if (!proofs.length) {
            return res.json({ success: true, rejectedCount: 0, message: 'No pending proofs left to reject.' });
        }

        const reviewer = req.admin?.username || 'admin';
        const pushQueue = [];
        let rejectedCount = 0;

        for (const proof of proofs) {
            proof.status = isFinal ? 'rejected_final' : 'rejected';
            proof.rejectionReason = reason;
            proof.reviewedAt = new Date();
            proof.reviewedBy = reviewer;
            await proof.save();

            if (proof.userId && proof.offerId) {
                await DailyTaskProof.deleteMany({
                    _id: { $ne: proof._id },
                    userId: proof.userId,
                    offerId: proof.offerId,
                    status: 'pending'
                }).catch(() => {});
            }

            if (isFinal) {
                const formattedAppName = (proof.appName || 'gamedost').toLowerCase().replace(/\s/g, '');
                const existingLog = await PostbackLogs.findOne({
                    appName: formattedAppName,
                    userId: proof.userId,
                    offerId: proof.offerId
                });

                if (!existingLog) {
                    await PostbackLogs.create({
                        appName: formattedAppName,
                        userId: proof.userId,
                        txnId: `proof_reject_${proof._id}_${Date.now()}`,
                        offerId: proof.offerId,
                        eventId: proof.eventId || '',
                        coins: 0,
                        payout: 0,
                        responseStatus: 200,
                        payload: { source: 'ADMIN_PROOF_BULK_REJECT_FINAL', proofId: String(proof._id), reason, status: 'rejected_final' },
                        userEmail: proof.userEmail || '',
                        completedAt: new Date(),
                    });
                }
            }

            rejectedCount++;
            pushQueue.push({
                userId: proof.userId,
                offerName: proof.offerName || 'Daily Task'
            });
        }

        setImmediate(async () => {
            try {
                const { sendNotificationViaApi } = require('../admin/middlewares/send-notification-api');
                if (typeof sendNotificationViaApi === 'function') {
                    for (const item of pushQueue) {
                        await sendNotificationViaApi({
                            title: isFinal ? 'Offer Verification Rejected' : 'Offer Proof Needs Re-upload',
                            body: isFinal
                                ? `Your verification for "${item.offerName}" was permanently rejected. Reason: ${reason}`
                                : `Your verification for "${item.offerName}" was rejected. Reason: ${reason}. Please submit a valid proof.`,
                            userId: item.userId
                        }).catch(() => {});
                    }
                }
            } catch (_) { }
        });

        return res.json({
            success: true,
            rejectedCount,
            message: isFinal
                ? `${rejectedCount} proof(s) permanently rejected (0 Coins).`
                : `${rejectedCount} proof(s) rejected (Users allowed to re-upload).`
        });
    } catch (err) {
        console.error('🔥 Error bulk rejecting task screenshot proofs:', err);
        return res.status(500).json({ success: false, message: 'Server error' });
    }
});

// =================== DAILY TASK CATEGORIES ==========================
router.get('/daily-task-categories', adminAuth, checkPermission('dailyTasks', 'watchEarn'), async (req, res) => {
    try {
        await connectMongo();
        const categories = await DailyTaskCategory.find().sort({ name: 1 }).lean();
        res.json({ success: true, categories });
    } catch (err) {
        console.error('Error fetching categories:', err);
        res.status(500).json({ success: false, message: 'Internal server error: ' + err.message });
    }
});

router.post('/daily-task-categories', adminAuth, checkPermission('dailyTasks', 'watchEarn'), async (req, res) => {
    try {
        await connectMongo();
        const { name } = req.body || {};
        if (!name || !name.trim()) {
            return res.status(400).json({ success: false, message: 'Category name is required' });
        }
        const trimmedName = name.trim();

        // Case-insensitive check
        const existing = await DailyTaskCategory.findOne({ name: { $regex: new RegExp(`^${trimmedName}$`, 'i') } });
        if (existing) {
            return res.status(400).json({ success: false, message: 'Category already exists' });
        }

        const newCategory = new DailyTaskCategory({ name: trimmedName });
        await newCategory.save();
        res.json({ success: true, category: newCategory });
    } catch (err) {
        console.error('Error adding category:', err);
        res.status(500).json({ success: false, message: 'Internal server error: ' + err.message });
    }
});

router.delete('/daily-task-categories/:id', adminAuth, checkPermission('dailyTasks', 'watchEarn'), async (req, res) => {
    try {
        await connectMongo();
        const id = req.params.id;
        const deleted = await DailyTaskCategory.findByIdAndDelete(id);
        if (!deleted) {
            return res.status(404).json({ success: false, message: 'Category not found' });
        }
        res.json({ success: true, message: 'Category deleted successfully' });
    } catch (err) {
        console.error('Error deleting category:', err);
        res.status(500).json({ success: false, message: 'Internal server error: ' + err.message });
    }
});

router.post('/daily-task-stats', adminAuth, checkPermission('dailyTasks', 'watchEarn'), async (req, res) => {
    try {
        await connectMongo();

        const { offerIds, start, end } = req.body || {};
        if (!start || !end) {
            return res.status(400).json({
                success: false,
                message: 'start and end date are required',
            });
        }

        const startDate = new Date(`${String(start).trim()}T00:00:00.000+05:30`);
        const endDate = new Date(`${String(end).trim()}T23:59:59.999+05:30`);
        if (Number.isNaN(startDate.getTime()) || Number.isNaN(endDate.getTime()) || startDate > endDate) {
            return res.status(400).json({
                success: false,
                message: 'Invalid date range',
            });
        }

        const normalizedOfferIds = Array.isArray(offerIds)
            ? offerIds.map((id) => String(id || '').trim()).filter(Boolean)
            : [];

        if (!normalizedOfferIds.length) {
            return res.status(400).json({
                success: false,
                message: 'offerIds are required',
            });
        }

        const matchStage = {
            offerId: { $in: normalizedOfferIds },
            createdAt: { $gte: startDate, $lte: endDate },
        };

        const graphPipeline = [
            { $match: matchStage },
            {
                $group: {
                    _id: {
                        $dateToString: {
                            format: '%Y-%m-%d',
                            date: '$createdAt',
                            timezone: IST_TIMEZONE,
                        },
                    },
                    totalCount: { $sum: 1 },
                    totalPayout: {
                        $sum: {
                            $convert: {
                                input: '$payout',
                                to: 'double',
                                onError: 0,
                                onNull: 0,
                            },
                        },
                    },
                },
            },
            { $sort: { _id: 1 } },
            {
                $project: {
                    date: '$_id',
                    count: '$totalCount',
                    payout: '$totalPayout',
                    _id: 0,
                },
            },
        ];

        const csvPipeline = [
            { $match: matchStage },
            {
                $group: {
                    _id: {
                        oid: '$offerId',
                        date: {
                            $dateToString: {
                                format: '%Y-%m-%d',
                                date: '$createdAt',
                                timezone: IST_TIMEZONE,
                            },
                        },
                    },
                    count: { $sum: 1 },
                    payout: {
                        $sum: {
                            $convert: {
                                input: '$payout',
                                to: 'double',
                                onError: 0,
                                onNull: 0,
                            },
                        },
                    },
                },
            },
            { $sort: { '_id.date': 1 } },
            {
                $project: {
                    offerId: '$_id.oid',
                    date: '$_id.date',
                    count: 1,
                    payout: 1,
                    _id: 0,
                },
            },
        ];

        const [graphData, csvData] = await Promise.all([
            PostbackLogs.aggregate(graphPipeline),
            PostbackLogs.aggregate(csvPipeline),
        ]);

        const totals = graphData.reduce((acc, item) => {
            acc.count += Number(item.count) || 0;
            acc.payout += Number(item.payout) || 0;
            return acc;
        }, { count: 0, payout: 0 });

        return res.json({
            success: true,
            graphData,
            csvData,
            totals,
        });

    } catch (err) {
        console.error('daily-task-stats error', err);
        return res.status(500).json({
            success: false,
            message: 'Internal Server Error',
        });
    }
});

// =================== PLAY GAMES MANAGEMENT ==========================
router.get('/play-games', adminAuth, checkPermission('games'), async (req, res) => {
    try {
        await connectMongo();
        const games = await PlayGames.find({}).sort({ createdAt: -1 }).lean().exec();
        const firebaseServices = req.firebaseServices || [];
        const activeApp = pickFirebaseService(firebaseServices, req.query.appName) || firebaseServices[0] || {};
        return res.render('play-games/manage', {
            games,
            firebaseServices,
            activeAppName: activeApp.appName || '',
            activePage: 'games',
        });
    } catch (err) {
        console.error('🔥 Error loading play games page:', err);
        return res.status(500).send('Internal server error');
    }
});

router.post('/play-games', adminAuth, checkPermission('games'), async (req, res) => {
    try {
        await connectMongo();
        const body = req.body || {};

        const payload = {
            imagePath: String(body.imagePath || '').trim(),
            offerName: String(body.offerName || '').trim(),
            category: String(body.category || '').trim(),
            trackingTime: body.trackingTime === '' || body.trackingTime === null || body.trackingTime === undefined ? 0 : Number(body.trackingTime),
            payout: Number(body.payout),
            redirectionUrl: String(body.redirectionUrl || '').trim(),
            enabled: (body.enabled === true || body.enabled === 'true' || body.enabled === '1'),
            maxPlaysPerUser: body.maxPlaysPerUser === '' || body.maxPlaysPerUser === null || body.maxPlaysPerUser === undefined ? -1 : Number(body.maxPlaysPerUser),
            dailyEnabled: (body.dailyEnabled === true || body.dailyEnabled === 'true' || body.dailyEnabled === '1'),
            maxPlaysPerDay: body.maxPlaysPerDay === '' || body.maxPlaysPerDay === null || body.maxPlaysPerDay === undefined ? 1 : Number(body.maxPlaysPerDay),
        };

        if (!payload.imagePath || !payload.offerName || !payload.category || !payload.redirectionUrl) {
            return res.status(400).json({
                success: false,
                message: 'imagePath, offerName, category and redirectionUrl are required'
            });
        }
        if (Number.isNaN(payload.payout) || payload.payout < 0) {
            return res.status(400).json({ success: false, message: 'payout must be a non-negative number' });
        }
        if (Number.isNaN(payload.trackingTime) || payload.trackingTime < 0) {
            return res.status(400).json({ success: false, message: 'trackingTime must be a non-negative number' });
        }
        if (Number.isNaN(payload.maxPlaysPerUser) || payload.maxPlaysPerUser < 0) {
            return res.status(400).json({ success: false, message: 'maxPlaysPerUser must be 0 (block) or >= 1 (limit), -1 = unlimited' });
        }
        if (Number.isNaN(payload.maxPlaysPerDay) || payload.maxPlaysPerDay < 1) {
            return res.status(400).json({ success: false, message: 'maxPlaysPerDay must be >= 1' });
        }

        const created = await PlayGames.create(payload);
        try { await cacheService.del('games:all_enabled'); } catch (_) { }
        return res.json({ success: true, message: 'Game added successfully', game: created });
    } catch (err) {
        if (err && err.code === 11000) {
            return res.status(409).json({ success: false, message: 'This redirectionUrl already exists' });
        }
        console.error('🔥 Error adding play game:', err);
        return res.status(500).json({ success: false, message: 'Internal server error' });
    }
});

router.patch('/play-games/:id', adminAuth, checkPermission('games'), async (req, res) => {
    try {
        await connectMongo();
        const body = req.body || {};
        const updates = {};
        const has = (k) => Object.prototype.hasOwnProperty.call(body, k);

        if (has('imagePath')) {
            const v = String(body.imagePath || '').trim();
            if (!v) return res.status(400).json({ success: false, message: 'imagePath cannot be empty' });
            updates.imagePath = v;
        }

        if (has('offerName')) {
            const v = String(body.offerName || '').trim();
            if (!v) return res.status(400).json({ success: false, message: 'offerName cannot be empty' });
            updates.offerName = v;
        }

        if (has('category')) {
            const v = String(body.category || '').trim();
            if (!v) return res.status(400).json({ success: false, message: 'category cannot be empty' });
            updates.category = v;
        }

        if (has('redirectionUrl')) {
            const v = String(body.redirectionUrl || '').trim();
            if (!v) return res.status(400).json({ success: false, message: 'redirectionUrl cannot be empty' });
            updates.redirectionUrl = v;
        }

        if (has('payout')) {
            const n = Number(body.payout);
            if (Number.isNaN(n) || n < 0) return res.status(400).json({ success: false, message: 'payout must be a non-negative number' });
            updates.payout = n;
        }

        if (has('trackingTime')) {
            const n = Number(body.trackingTime);
            if (Number.isNaN(n) || n < 0) return res.status(400).json({ success: false, message: 'trackingTime must be a non-negative number' });
            updates.trackingTime = n;
        }

        if (has('enabled')) {
            updates.enabled = (body.enabled === true || body.enabled === 'true' || body.enabled === '1');
        }

        if (has('maxPlaysPerUser')) {
            const n = Number(body.maxPlaysPerUser);
            if (Number.isNaN(n) || n < 0) return res.status(400).json({ success: false, message: 'maxPlaysPerUser must be 0 (block) or >= 1' });
            updates.maxPlaysPerUser = n;
        }

        if (has('dailyEnabled')) {
            updates.dailyEnabled = (body.dailyEnabled === true || body.dailyEnabled === 'true' || body.dailyEnabled === '1');
        }

        if (has('maxPlaysPerDay')) {
            const n = Number(body.maxPlaysPerDay);
            if (Number.isNaN(n) || n < 1) return res.status(400).json({ success: false, message: 'maxPlaysPerDay must be >= 1' });
            updates.maxPlaysPerDay = n;
        }

        if (!Object.keys(updates).length) {
            return res.status(400).json({ success: false, message: 'No valid fields to update' });
        }

        const updated = await PlayGames.findByIdAndUpdate(
            req.params.id,
            { $set: updates },
            { returnDocument: 'after', runValidators: true }
        ).lean().exec();

        if (!updated) return res.status(404).json({ success: false, message: 'Game not found' });
        try { await cacheService.del('games:all_enabled'); } catch (_) { }
        return res.json({ success: true, message: 'Game updated successfully', game: updated });
    } catch (err) {
        if (err && err.code === 11000) {
            return res.status(409).json({ success: false, message: 'This redirectionUrl already exists' });
        }
        console.error('🔥 Error updating play game:', err);
        return res.status(500).json({ success: false, message: 'Internal server error' });
    }
});

router.delete('/play-games/:id', adminAuth, checkPermission('games'), async (req, res) => {
    try {
        await connectMongo();

        const deleted = await PlayGames.findByIdAndDelete(req.params.id).lean().exec();
        if (!deleted) {
            return res.status(404).json({
                success: false,
                message: 'Game not found',
            });
        }

        try { await cacheService.del('games:all_enabled'); } catch (_) { }
        return res.json({
            success: true,
            message: 'Game deleted successfully',
        });
    } catch (err) {
        console.error('🔥 Error deleting play game:', err);
        return res.status(500).json({
            success: false,
            message: 'Internal server error',
        });
    }
});

// =================== READ EARN MANAGEMENT ==========================
router.get('/read-earn', adminAuth, checkPermission('readEarn'), async (req, res) => {
    try {
        await connectMongo();
        let configDoc = await ReadEarn.findOne({}).sort({ updatedAt: -1 }).exec();

        if (configDoc) {
            const pendingLimit = Number(configDoc.pendingLimits);
            const applyAt = toDateOrNull(configDoc.pendingLimitsApplyAt);
            if (Number.isFinite(pendingLimit) && pendingLimit > 0 && applyAt && applyAt <= new Date()) {
                configDoc.limits = pendingLimit;
                configDoc.pendingLimits = null;
                configDoc.pendingLimitsApplyAt = null;
                await configDoc.save();
            }
        }

        // Get start of today in IST timezone relative to UTC
        const now = new Date();
        const todayStr = now.toLocaleDateString('en-CA', { timeZone: 'Asia/Kolkata' }); // YYYY-MM-DD
        const startOfToday = new Date(`${todayStr}T00:00:00.000+05:30`);

        const [allTimeCount, todayCount, top5Grouped] = await Promise.all([
            ReadEarnLogs.countDocuments({}),
            ReadEarnLogs.countDocuments({ createdAt: { $gte: startOfToday } }),
            ReadEarnLogs.aggregate([
                { $group: { _id: '$url', count: { $sum: 1 } } },
                { $sort: { count: -1 } },
                { $limit: 5 }
            ])
        ]);

        const topUrls = top5Grouped.map(item => ({
            url: item._id,
            count: item.count
        }));

        let config = configDoc?.toObject ? configDoc.toObject() : null;
        if (config && Array.isArray(config.urlsList) && config.urlsList.length > 0) {
            const urls = config.urlsList.map(item => String(item.url || '').trim()).filter(Boolean);
            const logCounts = await ReadEarnLogs.aggregate([
                { $match: { url: { $in: urls } } },
                { $group: { _id: '$url', count: { $sum: 1 } } }
            ]);
            const clickMap = {};
            logCounts.forEach(item => {
                clickMap[String(item._id).trim()] = item.count;
            });
            config.urlsList = config.urlsList.map(item => ({
                ...item,
                clicks: clickMap[String(item.url || '').trim()] || 0
            }));
        }

        const firebaseServices = req.firebaseServices || [];
        const activeApp = pickFirebaseService(firebaseServices, req.query.appName) || firebaseServices[0] || {};

        return res.render('read-earn/manage', {
            config: config || null,
            firebaseServices,
            activeAppName: activeApp.appName || '',
            activePage: 'read-earn',
            stats: {
                totalUrls: config?.urlsList?.length || 0,
                totalClicks: allTimeCount || 0,
                todayClicks: todayCount || 0,
                topUrls: topUrls || []
            }
        });
    } catch (err) {
        console.error('🔥 Error loading read earn page:', err);
        return res.status(500).send('Internal server error');
    }
});

router.post('/read-earn/save', adminAuth, checkPermission('readEarn'), async (req, res) => {
    try {
        await connectMongo();
        const body = req.body || {};

        // Log payload to file for debugging
        const fs = require('fs');
        try {
            fs.writeFileSync('scratch/save_payload.json', JSON.stringify(body, null, 2));
        } catch (e) {
            console.error("Failed to write save_payload.json:", e);
        }

        const limits = Number(body.limits);
        const enabled = (body.enabled === true || body.enabled === 'true' || body.enabled === '1');
        const urlsListRaw = Array.isArray(body.urlsList) ? body.urlsList : [];

        if (Number.isNaN(limits) || limits < 1) {
            return res.status(400).json({
                success: false,
                message: 'limits must be a number >= 1'
            });
        }

        const urlsList = urlsListRaw
            .map(item => {
                const doc = {
                    url: String(item?.url || '').trim(),
                    payout: Number(item?.payout),
                    trackingTime: item?.trackingTime === '' || item?.trackingTime === null || item?.trackingTime === undefined
                        ? 0
                        : Number(item?.trackingTime),
                    enabled: (item?.enabled === true || item?.enabled === 'true' || item?.enabled === '1'),
                    verificationEnabled: (item?.verificationEnabled === true || item?.verificationEnabled === 'true' || item?.verificationEnabled === '1'),
                    verificationTitle: String(item?.verificationTitle || '').trim(),
                    verificationDomain: String(item?.verificationDomain || '').trim(),
                };
                if (item?.id && mongoose.Types.ObjectId.isValid(item.id)) {
                    doc._id = new mongoose.Types.ObjectId(item.id);
                }
                return doc;
            })
            .filter(item => item.url);

        if (!urlsList.length) {
            return res.status(400).json({
                success: false,
                message: 'At least one URL is required'
            });
        }

        for (const item of urlsList) {
            if (Number.isNaN(item.payout) || item.payout < 0) {
                return res.status(400).json({
                    success: false,
                    message: 'Each payout must be a number >= 0'
                });
            }
            if (Number.isNaN(item.trackingTime) || item.trackingTime < 0) {
                return res.status(400).json({
                    success: false,
                    message: 'Each trackingTime must be a number >= 0'
                });
            }
        }

        const existing = await ReadEarn.findOne({}).sort({ updatedAt: -1 }).exec();
        const now = new Date();
        const nextApplyAt = getNextIstMidnightUtcDate(now);
        let updated;
        let pendingLimitScheduled = false;

        if (!existing) {
            updated = await ReadEarn.create({
                limits,
                urlsList,
                enabled,
            });
        } else {
            existing.urlsList = urlsList;
            existing.markModified('urlsList');
            existing.enabled = enabled;

            const currentLimit = Number(existing.limits) || 0;
            const pendingLimit = Number(existing.pendingLimits);
            const hasPendingLimit = Number.isFinite(pendingLimit) && pendingLimit > 0;

            if (limits !== currentLimit) {
                if (!hasPendingLimit || pendingLimit !== limits) {
                    existing.pendingLimits = limits;
                    existing.pendingLimitsApplyAt = nextApplyAt;
                    pendingLimitScheduled = true;
                }
            }

            updated = await existing.save();
        }

        try { await cacheService.del('readearn:config'); } catch (_) { }

        const payload = updated?.toObject ? updated.toObject() : updated;
        const pendingDate = toDateOrNull(payload?.pendingLimitsApplyAt);
        const pendingActive = Number.isFinite(Number(payload?.pendingLimits)) && Number(payload?.pendingLimits) > 0;
        const pendingLimitLabel = pendingDate
            ? DateTime.fromJSDate(pendingDate).setZone(IST_TIMEZONE).toFormat('dd LLL yyyy, hh:mm a')
            : null;

        return res.json({
            success: true,
            message: pendingLimitScheduled
                ? `Read & Earn config saved. New daily limit will apply on ${pendingLimitLabel} IST`
                : 'Read & Earn config saved',
            config: payload,
            pendingLimit: pendingActive ? Number(payload.pendingLimits) : null,
            pendingApplyAt: pendingDate ? pendingDate.toISOString() : null,
        });
    } catch (err) {
        console.error('🔥 Error saving read earn config:', err);
        return res.status(500).json({
            success: false,
            message: 'Internal server error'
        });
    }
});

router.post('/read-earn-stats', adminAuth, checkPermission('readEarn'), async (req, res) => {
    try {
        await connectMongo();

        const { offerIds, start, end } = req.body || {};
        if (!start || !end) {
            return res.status(400).json({
                success: false,
                message: 'start and end date are required',
            });
        }

        const startDate = new Date(`${String(start).trim()}T00:00:00.000+05:30`);
        const endDate = new Date(`${String(end).trim()}T23:59:59.999+05:30`);

        if (Number.isNaN(startDate.getTime()) || Number.isNaN(endDate.getTime()) || startDate > endDate) {
            return res.status(400).json({
                success: false,
                message: 'Invalid date range',
            });
        }

        const normalizedOfferIds = Array.isArray(offerIds)
            ? offerIds.map((id) => String(id || '').trim()).filter(Boolean)
            : [];

        const matchStage = {
            createdAt: { $gte: startDate, $lte: endDate },
        };

        if (normalizedOfferIds.length) {
            matchStage.offerId = { $in: normalizedOfferIds };
        }

        const graphPipeline = [
            { $match: matchStage },
            {
                $group: {
                    _id: {
                        $dateToString: {
                            format: '%Y-%m-%d',
                            date: '$createdAt',
                            timezone: IST_TIMEZONE,
                        },
                    },
                    totalCount: { $sum: 1 },
                    totalPayout: {
                        $sum: {
                            $convert: {
                                input: '$payout',
                                to: 'double',
                                onError: 0,
                                onNull: 0,
                            },
                        },
                    },
                    urls: { $addToSet: '$url' }
                },
            },
            { $sort: { _id: 1 } },
            {
                $project: {
                    date: '$_id',
                    count: '$totalCount',
                    payout: '$totalPayout',
                    urls: 1,
                    _id: 0,
                },
            },
        ];

        const csvPipeline = [
            { $match: matchStage },
            {
                $group: {
                    _id: {
                        offerId: '$offerId',
                        date: {
                            $dateToString: {
                                format: '%Y-%m-%d',
                                date: '$createdAt',
                                timezone: IST_TIMEZONE,
                            },
                        },
                    },
                    count: { $sum: 1 },
                    payout: {
                        $sum: {
                            $convert: {
                                input: '$payout',
                                to: 'double',
                                onError: 0,
                                onNull: 0,
                            },
                        },
                    },
                    urls: { $addToSet: '$url' }
                },
            },
            { $sort: { '_id.date': 1 } },
            {
                $project: {
                    offerId: '$_id.offerId',
                    date: '$_id.date',
                    count: 1,
                    payout: 1,
                    urls: 1,
                    _id: 0,
                },
            },
        ];

        const [graphData, csvData] = await Promise.all([
            ReadEarnLogs.aggregate(graphPipeline),
            ReadEarnLogs.aggregate(csvPipeline),
        ]);

        const totals = graphData.reduce((acc, item) => {
            acc.count += Number(item.count) || 0;
            acc.payout += Number(item.payout) || 0;
            return acc;
        }, { count: 0, payout: 0 });

        return res.json({
            success: true,
            graphData,
            csvData,
            totals,
        });
    } catch (err) {
        console.error('read-earn-stats error', err);
        return res.status(500).json({
            success: false,
            message: 'Internal Server Error',
        });
    }
});

router.delete('/read-earn/url/:urlId', adminAuth, checkPermission('readEarn'), async (req, res) => {
    try {
        await connectMongo();
        const urlId = String(req.params.urlId || '').trim();

        if (!urlId) {
            return res.status(400).json({
                success: false,
                message: 'urlId is required',
            });
        }

        const config = await ReadEarn.findOne({}).sort({ updatedAt: -1 }).exec();
        if (!config) {
            return res.status(404).json({
                success: false,
                message: 'Read & Earn config not found',
            });
        }

        const before = config.urlsList.length;
        config.urlsList = config.urlsList.filter((item) => String(item?._id || '') !== urlId);

        if (config.urlsList.length === before) {
            return res.status(404).json({
                success: false,
                message: 'URL row not found',
            });
        }

        await config.save();
        try { await cacheService.del('readearn:config'); } catch (_) { }

        return res.json({
            success: true,
            message: 'URL deleted successfully',
        });
    } catch (err) {
        console.error('🔥 Error deleting read earn URL:', err);
        return res.status(500).json({
            success: false,
            message: 'Internal server error',
        });
    }
});

router.post('/read-earn/urls/bulk-delete', adminAuth, checkPermission('readEarn'), async (req, res) => {
    try {
        await connectMongo();
        const { ids } = req.body || {};

        if (!Array.isArray(ids) || ids.length === 0) {
            return res.status(400).json({
                success: false,
                message: 'ids array is required',
            });
        }

        const config = await ReadEarn.findOne({}).sort({ updatedAt: -1 }).exec();
        if (!config) {
            return res.status(404).json({
                success: false,
                message: 'Read & Earn config not found',
            });
        }

        const before = config.urlsList.length;
        const stringIds = ids.map(id => String(id).trim());
        config.urlsList = config.urlsList.filter((item) => !stringIds.includes(String(item?._id || '')));

        if (config.urlsList.length === before) {
            return res.status(404).json({
                success: false,
                message: 'No matching URL rows found to delete',
            });
        }

        await config.save();
        try { await cacheService.del('readearn:config'); } catch (_) { }

        return res.json({
            success: true,
            message: `${before - config.urlsList.length} URLs deleted successfully`,
        });
    } catch (err) {
        console.error('🔥 Error bulk deleting read earn URLs:', err);
        return res.status(500).json({
            success: false,
            message: 'Internal server error',
        });
    }
});


// =========================== GIVEAWAY MANAGEMENT =============================
router.get('/add-giveaway', adminAuth, checkPermission('giveaways'), (req, res) => {
    const firebaseServices = req.firebaseServices || [];
    const activeApp = pickFirebaseService(firebaseServices);

    res.render('giveaway/add', {
        firebaseServices,
        activeAppName: activeApp?.appName || '',
    });
});

router.get('/manage-giveaway', adminAuth, checkPermission('giveaways'), async (req, res) => {
    try {
        const firebaseServices = req.firebaseServices || [];
        const activeApp = pickFirebaseService(firebaseServices, req.query.appName) || firebaseServices[0] || {};

        await connectMongo();
        const giveawaysMongo = await Giveaway.find({}).sort({ createdAt: -1 }).lean();

        const giveaways = giveawaysMongo.map((data) => {
            return {
                id: data.giveawayId || data._id.toString(),
                _id: data._id.toString(),
                giveawayId: data.giveawayId || data._id.toString(),
                title: String(data.title || ''),
                description: String(data.description || ''),
                bannerUrl: String(data.image || data.bannerUrl || ''),
                totalSlots: Number(data.totalSlots || 0),
                joinedCount: Array.isArray(data.joinedUsers || data.participants) ? (data.joinedUsers || data.participants).length : 0,
                status: String(data.status || 'active'),
                createdAt: toIsoDate(data.createdAt),
                endDate: toIsoDate(data.endDate),
                declaresAt: toIsoDate(data.declaresAt || data.endDate || data.createdAt),
                declaredAt: toIsoDate(data.declaredAt),
            };
        });

        return res.render('giveaway/manage', {
            firebaseServices,
            activeAppName: activeApp.appName || '',
            activePage: 'giveaways',
            giveaways,
        });
    } catch (error) {
        console.error('🔥 Error loading giveaways:', error);
        return res.render('giveaway/manage', {
            firebaseServices: req.firebaseServices || [],
            activeAppName: '',
            giveaways: [],
        });
    }
});

router.patch('/giveaway/:id/winner-status', adminAuth, checkPermission('giveaways'), async (req, res) => {
    try {
        const { id } = req.params;
        const body = req.body || {};
        const userId = String(body.userId || '').trim();
        const status = String(body.status || '').trim();

        if (!userId) {
            return res.status(400).json({ success: false, message: 'userId is required' });
        }

        await connectMongo();
        const isObjectId = mongoose.Types.ObjectId.isValid(id);
        const query = isObjectId ? { $or: [{ _id: id }, { giveawayId: id }] } : { giveawayId: id };
        const giveaway = await Giveaway.findOne(query);
        if (!giveaway) {
            return res.status(404).json({ success: false, message: 'Giveaway not found' });
        }

        if (!giveaway.winnerStatuses) giveaway.winnerStatuses = new Map();
        if (giveaway.winnerStatuses instanceof Map) {
            giveaway.winnerStatuses.set(userId, status);
        } else {
            giveaway.winnerStatuses[userId] = status;
        }
        giveaway.markModified('winnerStatuses');

        // If status changed to claimed manually by admin, credit coins if coins > 0
        if (status === 'claimed') {
            const winnerRanks = giveaway.winnerRanks || [];
            const match = winnerRanks.find(w => w && w.userId === userId);
            const rank = match ? match.rank : 1;
            const rewards = giveaway.rewards || [];
            const reward = rewards.find(r => r && r.productRank === rank) || rewards[0] || {};
            const coins = Number(reward.coins) || 0;
            if (coins > 0) {
                await User.updateOne({ userId }, { $inc: { coins: coins, totalEarnedCoins: coins } });
            }
        }

        await giveaway.save();
        try { await cacheService.del('giveaways:raw_list'); } catch (_) { }
        return res.json({ success: true, message: 'Winner status updated successfully' });
    } catch (error) {
        console.error('🔥 Error updating winner status:', error);
        return res.status(500).json({ success: false, message: 'Internal server error' });
    }
});

router.patch('/giveaway/:id/member-priority', adminAuth, checkPermission('giveaways'), async (req, res) => {
    try {
        const { id } = req.params;
        const body = req.body || {};
        const userId = String(body.userId || '').trim();
        const prioritized = (body.prioritized === true || body.prioritized === 'true' || body.prioritized === 1);
        const rank = parseInt(body.rank || 0) || 0;

        if (!userId) {
            return res.status(400).json({ success: false, message: 'userId is required' });
        }

        await connectMongo();
        const isObjectId = mongoose.Types.ObjectId.isValid(id);
        const query = isObjectId ? { $or: [{ _id: id }, { giveawayId: id }] } : { giveawayId: id };
        const giveaway = await Giveaway.findOne(query);
        if (!giveaway) {
            return res.status(404).json({ success: false, message: 'Giveaway not found' });
        }

        if (!giveaway.priorityUsers) giveaway.priorityUsers = [];
        if (prioritized) {
            if (!giveaway.priorityUsers.includes(userId)) {
                giveaway.priorityUsers.push(userId);
            }
        } else {
            giveaway.priorityUsers = giveaway.priorityUsers.filter(u => u !== userId);
        }

        if (!giveaway.assignedRanks) giveaway.assignedRanks = [];
        giveaway.assignedRanks = giveaway.assignedRanks.filter(r => r.userId !== userId && (rank === 0 || r.rank !== rank));
        if (rank > 0) {
            giveaway.assignedRanks.push({ userId, rank });
        }

        await giveaway.save();
        try { await cacheService.del('giveaways:raw_list'); } catch (_) { }
        return res.json({ success: true, message: 'Member priority and rank updated successfully' });
    } catch (error) {
        console.error('🔥 Error updating member priority:', error);
        return res.status(500).json({ success: false, message: 'Internal server error' });
    }
});

router.get(['/giveaway/:id/details', '/admin/giveaway/:id/details'], adminAuth, checkPermission('giveaways'), async (req, res) => {
    try {
        const { id } = req.params;
        await connectMongo();
        const isObjectId = mongoose.Types.ObjectId.isValid(id);
        const query = isObjectId ? { $or: [{ _id: id }, { giveawayId: id }] } : { giveawayId: id };
        const giveaway = await Giveaway.findOne(query).lean();

        if (!giveaway) {
            return res.status(404).json({ success: false, message: 'Giveaway not found' });
        }

        const participantIds = giveaway.joinedUsers || giveaway.participants || [];
        const winnerIds = giveaway.winners || [];

        const allUserIds = Array.from(new Set([...participantIds, ...winnerIds]));
        const dbUsers = await User.find({ userId: { $in: allUserIds } }).lean();

        const userMap = {};
        dbUsers.forEach(u => {
            userMap[u.userId] = {
                name: u.displayName || u.name || '',
                email: u.email || '',
                photoUrl: u.photoUrl || '',
            };
        });

        const joinedAtMap = {};
        if (Array.isArray(giveaway.joinedHistory)) {
            giveaway.joinedHistory.forEach(h => {
                if (h && h.userId) joinedAtMap[h.userId] = h.joinedAt;
            });
        }
        const prioritySet = new Set(giveaway.priorityUsers || []);
        const assignedRankMap = {};
        if (Array.isArray(giveaway.assignedRanks)) {
            giveaway.assignedRanks.forEach(ar => {
                if (ar && ar.userId) assignedRankMap[ar.userId] = ar.rank;
            });
        }
        const winnerRankMap = {};
        if (Array.isArray(giveaway.winnerRanks)) {
            giveaway.winnerRanks.forEach(wr => {
                if (wr && wr.userId) winnerRankMap[wr.userId] = wr.rank;
            });
        }

        const winnerStatusesMap = giveaway.winnerStatuses ? (giveaway.winnerStatuses instanceof Map ? Object.fromEntries(giveaway.winnerStatuses) : giveaway.winnerStatuses) : {};

        const rewards = giveaway.rewards || [];
        const rewardByRank = {};
        rewards.forEach(rw => {
            if (rw) rewardByRank[rw.productRank || 1] = rw;
        });

        const participants = participantIds.map(uid => ({
            userId: uid,
            name: userMap[uid]?.name || '',
            email: userMap[uid]?.email || '',
            photoUrl: userMap[uid]?.photoUrl || '',
            joinedAt: toIsoDate(joinedAtMap[uid] || giveaway.updatedAt || giveaway.createdAt || new Date()),
            prioritized: prioritySet.has(uid),
            assignedRank: assignedRankMap[uid] || 0,
        }));

        const winners = winnerIds.map((uid, index) => {
            const rank = winnerRankMap[uid] || assignedRankMap[uid] || (index + 1);
            const reward = rewardByRank[rank] || rewards[index] || {};
            const isAuto = reward.autoDistribute !== false;
            const currentStatus = winnerStatusesMap[uid] || (isAuto ? 'claimed' : 'requested');
            return {
                userId: uid,
                name: userMap[uid]?.name || '',
                email: userMap[uid]?.email || '',
                photoUrl: userMap[uid]?.photoUrl || '',
                joinedAt: toIsoDate(joinedAtMap[uid] || giveaway.updatedAt || giveaway.createdAt || new Date()),
                declaredAt: toIsoDate(giveaway.declaredAt || giveaway.declaresAt || giveaway.updatedAt || new Date()),
                prioritized: prioritySet.has(uid),
                rank: rank,
                rewardName: reward.productName || 'Reward',
                rewardImage: reward.productImage || '',
                status: currentStatus,
            };
        });

        return res.json({
            success: true,
            data: {
                id: giveaway.giveawayId || giveaway._id.toString(),
                _id: giveaway._id.toString(),
                giveawayId: giveaway.giveawayId || giveaway._id.toString(),
                title: String(giveaway.title || ''),
                description: String(giveaway.description || ''),
                bannerUrl: String(giveaway.image || giveaway.bannerUrl || ''),
                totalSlots: Number(giveaway.totalSlots || 0),
                joinedCount: participantIds.length,
                status: String(giveaway.status || 'active'),
                createdAt: toIsoDate(giveaway.createdAt),
                startsAt: toIsoDate(giveaway.startsAt || giveaway.createdAt),
                endDate: toIsoDate(giveaway.endDate),
                declaresAt: toIsoDate(giveaway.declaresAt || giveaway.endDate),
                declaredAt: toIsoDate(giveaway.declaredAt || (giveaway.status === 'declared' || giveaway.status === 'completed' ? giveaway.updatedAt : null)),
                rewards: giveaway.rewards || [],
                participants,
                winners,
            }
        });
    } catch (error) {
        console.error('🔥 Error loading giveaway details:', error);
        return res.status(500).json({ success: false, message: 'Internal server error' });
    }
});

router.post(['/giveaway/:id/declare', '/admin/giveaway/:id/declare'], adminAuth, checkPermission('giveaways'), async (req, res) => {
    try {
        const { id } = req.params;
        await connectMongo();

        const isObjectId = mongoose.Types.ObjectId.isValid(id);
        const query = isObjectId ? { $or: [{ _id: id }, { giveawayId: id }] } : { giveawayId: id };

        let giveaway = await Giveaway.findOne(query);
        if (!giveaway && isObjectId) {
            giveaway = await Giveaway.findById(id).catch(() => null);
        }
        if (!giveaway) {
            giveaway = await Giveaway.findOne({ giveawayId: id }).catch(() => null);
        }

        if (!giveaway) {
            return res.status(404).json({ success: false, message: 'Giveaway not found' });
        }

        const participants = [
            ...(giveaway.joinedUsers || []),
            ...(giveaway.participants || []),
            ...((giveaway.joinedHistory || []).map(h => h && h.userId).filter(Boolean)),
            ...((giveaway.assignedRanks || []).map(r => r && r.userId).filter(Boolean)),
            ...(giveaway.priorityUsers || [])
        ].filter((v, i, a) => v && a.indexOf(v) === i);

        if (participants.length === 0) {
            await Giveaway.updateOne(
                { _id: giveaway._id },
                {
                    $set: {
                        winners: [],
                        winnerRanks: [],
                        status: 'declared',
                        declaresAt: new Date(),
                        declaredAt: new Date(),
                    }
                }
            );
            try { await cacheService.del('giveaways:raw_list'); } catch (_) {}
            return res.json({ success: true, message: 'Giveaway marked as declared (0 participants)', winners: [] });
        }

        const rewards = Array.isArray(giveaway.rewards) && giveaway.rewards.length > 0
            ? giveaway.rewards
            : [{ productRank: 1, productName: 'Grand Prize', coins: giveaway.prizeCoins || 100 }];

        const numRewards = Math.min(rewards.length, participants.length);
        const assignedRanks = giveaway.assignedRanks || [];
        const priorityUsers = giveaway.priorityUsers || [];

        // Build map for explicit assigned ranks: rankNumber -> userId
        const rankToUserMap = {};
        assignedRanks.forEach(ar => {
            if (ar && ar.rank > 0 && ar.userId && participants.includes(ar.userId)) {
                rankToUserMap[ar.rank] = ar.userId;
            }
        });

        const winnersList = [];
        const usedUserIds = new Set();

        // 1. Assign explicit assigned rank users first
        for (let r = 1; r <= numRewards; r++) {
            if (rankToUserMap[r] && !usedUserIds.has(rankToUserMap[r])) {
                const uid = rankToUserMap[r];
                winnersList.push({ userId: uid, rank: r });
                usedUserIds.add(uid);
            }
        }

        // 2. Fill unassigned ranks with remaining priority users first, then remaining genuine participants
        const remainingParticipants = participants.filter(uid => !usedUserIds.has(uid));
        const remainingPriority = remainingParticipants.filter(uid => priorityUsers.includes(uid));

        for (let r = 1; r <= numRewards; r++) {
            if (winnersList.some(w => w.rank === r)) continue;

            let winnerId = null;
            if (remainingPriority.length > 0) {
                const idx = Math.floor(Math.random() * remainingPriority.length);
                winnerId = remainingPriority[idx];
                remainingPriority.splice(idx, 1);
                const pos = remainingParticipants.indexOf(winnerId);
                if (pos !== -1) remainingParticipants.splice(pos, 1);
            } else if (remainingParticipants.length > 0) {
                const idx = Math.floor(Math.random() * remainingParticipants.length);
                winnerId = remainingParticipants[idx];
                remainingParticipants.splice(idx, 1);
            }

            if (winnerId) {
                winnersList.push({ userId: winnerId, rank: r });
                usedUserIds.add(winnerId);
            }
        }

        const winnerStatusesMap = {};
        for (const w of winnersList) {
            const reward = (giveaway.rewards || []).find(r => r && r.productRank === w.rank) || (giveaway.rewards || [])[0] || {};
            const coins = Number(reward.coins) || (w.rank === 1 ? (giveaway.prizeCoins || 0) : 0);
            const isAuto = reward.autoDistribute !== false;

            if (isAuto && coins > 0) {
                // Auto result ON & Coins reward: credit coins immediately, log history, send push notification
                await User.updateOne({ userId: w.userId }, { $inc: { coins: coins, totalEarnedCoins: coins } }).catch(() => { });
                await RewardHistory.create({
                    appName: giveaway.appName || '',
                    userId: w.userId,
                    provider: `Giveaway Reward (${giveaway.title || 'Giveaway'})`,
                    coins: coins,
                    rewardType: 'coin',
                    orderId: `gw_${giveaway.giveawayId || giveaway._id}_${w.userId}_${Date.now()}`,
                    timestamp: new Date()
                }).catch(err => console.error('⚠️ RewardHistory create warning:', err));

                winnerStatusesMap[w.userId] = 'claimed';

                // Send OneSignal push notification
                try {
                    const { sendNotificationViaApi } = require('../admin/middlewares/send-notification-api');
                    if (typeof sendNotificationViaApi === 'function') {
                        await sendNotificationViaApi({
                            title: '🎉 Giveaway Winner!',
                            body: `Congratulations! You won ${coins} coins in ${giveaway.title || 'Giveaway'}! Coins have been credited to your wallet.`,
                            userId: w.userId
                        });
                    }
                } catch (pushErr) {
                    console.error('⚠️ OneSignal push notification error:', pushErr.message);
                }
            } else if (!isAuto && coins > 0) {
                // Auto result OFF & Coins reward: Winner must manually claim in app -> status 'pending'
                winnerStatusesMap[w.userId] = 'pending';
            } else {
                // Physical product / item: status 'requested' (admin manually updates)
                winnerStatusesMap[w.userId] = 'requested';
            }
        }

        const now = new Date();
        await Giveaway.updateOne(
            { _id: giveaway._id },
            {
                $set: {
                    winners: winnersList.map(w => w.userId),
                    winnerRanks: winnersList,
                    winnerStatuses: winnerStatusesMap,
                    status: 'declared',
                    declaresAt: now,
                    declaredAt: now,
                    endDate: now,
                }
            }
        );
        try { await cacheService.del('giveaways:raw_list'); } catch (_) {}

        const winnerId = winnersList[0]?.userId || '';
        return res.json({ success: true, message: 'Giveaway winners declared successfully!', winnerId, winners: winnersList });
    } catch (error) {
        console.error('🔥 Error declaring giveaway:', error);
        return res.status(500).json({ success: false, message: 'Internal server error: ' + (error.message || error) });
    }
});

router.patch('/giveaway/:id', adminAuth, checkPermission('giveaways'), async (req, res) => {
    try {
        const { id } = req.params;
        const body = req.body || {};
        await connectMongo();

        const updates = {};
        if (body.appName) updates.appName = String(body.appName).trim();
        if (body.title) updates.title = String(body.title).trim();
        if (body.description) updates.description = String(body.description).trim();
        if (body.bannerUrl || body.image) {
            const url = String(body.bannerUrl || body.image).trim();
            updates.bannerUrl = url;
            updates.image = url;
        }
        if (body.totalSlots !== undefined && body.totalSlots !== null) updates.totalSlots = Number(body.totalSlots);
        if (body.rewards) updates.rewards = body.rewards;
        if (body.startsAt || body.createdAt) {
            const startDate = new Date(body.startsAt || body.createdAt);
            if (!isNaN(startDate.getTime())) {
                updates.startsAt = startDate;
                updates.createdAt = startDate;
            }
        }
        if (body.declaresAt || body.endDate) {
            const endDate = new Date(body.declaresAt || body.endDate);
            if (!isNaN(endDate.getTime())) {
                updates.declaresAt = endDate;
                updates.endDate = endDate;
            }
        }
        if (body.status) updates.status = String(body.status).trim();

        const isObjectId = mongoose.Types.ObjectId.isValid(id);
        const query = isObjectId ? { $or: [{ _id: id }, { giveawayId: id }] } : { giveawayId: id };
        await Giveaway.findOneAndUpdate(query, { $set: updates }, { new: true });
        try { await cacheService.del('giveaways:raw_list'); } catch (_) {}
        return res.json({ success: true, message: 'Giveaway updated successfully' });
    } catch (error) {
        console.error('🔥 Error updating giveaway:', error);
        return res.status(500).json({ success: false, message: 'Internal server error' });
    }
});

router.delete('/giveaway/:id', adminAuth, checkPermission('giveaways'), async (req, res) => {
    try {
        const { id } = req.params;
        await connectMongo();

        const isObjectId = mongoose.Types.ObjectId.isValid(id);
        const query = isObjectId ? { $or: [{ _id: id }, { giveawayId: id }] } : { giveawayId: id };
        await Giveaway.findOneAndDelete(query);
        try { await cacheService.del('giveaways:raw_list'); } catch (_) {}
        return res.json({
            success: true,
            message: 'Giveaway deleted successfully',
        });
    } catch (error) {
        console.error('🔥 Error deleting giveaway:', error);
        return res.status(500).json({ success: false, message: 'Internal server error' });
    }
});

router.post('/createGiveaway', adminAuth, checkPermission('giveaways'), async (req, res) => {
    try {
        const { appName, title, description, bannerUrl, totalSlots, rewards, startsAt, declaresAt } = req.body;

        if (!appName || !title || !description || !bannerUrl || !totalSlots || !rewards || !startsAt || !declaresAt) {
            return res.status(400).json({
                success: false,
                message: 'Missing required fields: appName, title, description, bannerUrl, totalSlots, rewards, startsAt, declaresAt'
            });
        }

        await connectMongo();

        const prizeCoins = Array.isArray(rewards) ? rewards.reduce((acc, r) => acc + (Number(r.coins) || 0), 0) : 100;
        const giveawayDoc = await Giveaway.create({
            giveawayId: 'gw_' + Date.now() + '_' + Math.random().toString(36).substring(2, 7),
            appName: appName || '',
            title,
            description,
            image: bannerUrl,
            bannerUrl: bannerUrl,
            prizeCoins: prizeCoins || 100,
            totalSlots: Number(totalSlots),
            joinedUsers: [],
            participants: [],
            winners: [],
            status: 'active',
            startsAt: new Date(startsAt),
            declaresAt: new Date(declaresAt),
            endDate: new Date(declaresAt),
            rewards: rewards || []
        });

        try { await cacheService.del('giveaways:raw_list'); } catch (_) { }

        return res.status(200).json({
            success: true,
            message: 'Giveaway created successfully',
            data: giveawayDoc,
        });
    } catch (error) {
        console.error('🔥 Error creating giveaway:', error?.message);
        return res.status(500).json({
            success: false,
            message: upstreamMessage || error?.message || 'Internal server error while creating giveaway'
        });
    }
});

// ADD APP BONUS
router.post('/add-app-bonus', adminAuth, checkPermission('users'), async (req, res) => {
    try {
        const body = req.body || {};
        const email = String(body.email || '').trim();
        const userId = String(body.userId || '').trim();
        const payout = Number(body.payout);

        if (!email && !userId) {
            return res.status(400).json({ success: false, message: 'email or userId is required' });
        }
        if (!Number.isFinite(payout) || payout <= 0) {
            return res.status(400).json({ success: false, message: 'payout must be a number > 0' });
        }

        await connectMongo();
        const conversionRate = await getAppConversionRate();
        const coins = Math.round(payout * conversionRate);

        const query = { $or: [] };
        if (userId) query.$or.push({ userId });
        if (email) query.$or.push({ email: email.toLowerCase() });

        const user = await User.findOne(query);
        if (!user) {
            return res.status(404).json({ success: false, message: 'User not found' });
        }

        user.coins = (Number(user.coins) || 0) + coins;
        user.totalCoins = (Number(user.totalCoins) || 0) + coins;
        await user.save();

        const appName = user.appName || req.body.appName || '';
        const orderId = `BONUS_${Date.now()}_${Math.floor(1000 + Math.random() * 9000)}`;

        await RewardHistory.create({
            appName: appName,
            orderId: orderId,
            userId: user.userId,
            userName: user.displayName || user.name || 'User',
            email: user.email || '',
            coins,
            provider: 'Admin Bonus',
            offerName: 'Bonus Credit',
            timestamp: new Date(),
        }).catch(err => console.error('⚠️ RewardHistory create warning:', err));

        // Send OneSignal push notification
        try {
            const sendNotificationViaApi = require('../admin/middlewares/send-notification-api');
            await sendNotificationViaApi({
                userId: user.userId,
                title: '💰 Bonus Added!',
                body: `🎉 Added +${coins} coins to your account!`,
            });
        } catch (pushErr) {
            console.error('⚠️ OneSignal push error:', pushErr?.message || pushErr);
        }

        return res.json({
            success: true,
            message: `App bonus of ${coins} coins credited successfully`,
            data: { coins }
        });
    } catch (err) {
        console.error('❌ App bonus error:', err);
        return res.status(500).json({ success: false, message: 'Failed to add app bonus' });
    }
});

// DEDUCT USER COINS
router.post('/deduct-user-coins', adminAuth, checkPermission('users'), async (req, res) => {
    try {
        const body = req.body || {};
        const email = String(body.email || '').trim();
        const userId = String(body.userId || '').trim();
        const payout = Number(body.payout);

        if (!email && !userId) {
            return res.status(400).json({ success: false, message: 'email or userId is required' });
        }
        if (!Number.isFinite(payout) || payout <= 0) {
            return res.status(400).json({ success: false, message: 'payout must be a number > 0' });
        }

        await connectMongo();
        const conversionRate = await getAppConversionRate();
        const coins = Math.round(payout * conversionRate);

        const query = { $or: [] };
        if (userId) query.$or.push({ userId });
        if (email) query.$or.push({ email: email.toLowerCase() });

        const user = await User.findOne(query);
        if (!user) {
            return res.status(404).json({ success: false, message: 'User not found' });
        }

        const currentCoins = Number(user.coins) || 0;
        if (currentCoins < coins) {
            return res.status(400).json({ success: false, message: `Insufficient wallet balance (${currentCoins} coins available)` });
        }

        user.coins = Math.max(0, currentCoins - coins);
        await user.save();

        const appName = user.appName || req.body.appName || '';
        const orderId = `DEDUCT_${Date.now()}_${Math.floor(1000 + Math.random() * 9000)}`;

        await RewardHistory.create({
            appName: appName,
            orderId: orderId,
            userId: user.userId,
            userName: user.displayName || user.name || 'User',
            email: user.email || '',
            coins: -coins,
            provider: 'Deducted By Admin',
            offerName: 'Admin Coins Deduction',
            timestamp: new Date(),
        }).catch(err => console.error('⚠️ RewardHistory create warning:', err));

        // Send OneSignal push notification
        try {
            const sendNotificationViaApi = require('../admin/middlewares/send-notification-api');
            await sendNotificationViaApi({
                userId: user.userId,
                title: '📉 Coins Deducted',
                body: `⚠️ Deducted ${coins} coins from your account.`,
            });
        } catch (pushErr) {
            console.error('⚠️ OneSignal push error:', pushErr?.message || pushErr);
        }

        return res.json({
            success: true,
            message: `Deducted ${coins} coins successfully`,
            data: { coins, afterCoins: user.coins }
        });
    } catch (err) {
        console.error('❌ Deduct user coins error:', err);
        return res.status(500).json({ success: false, message: 'Failed to deduct coins' });
    }
});

// FULL ACCOUNT DOC DELETE
router.post('/delete-user-account', adminAuth, checkPermission('users'), async (req, res) => {
    try {
        const body = req.body || {};
        const email = String(body.email || '').trim();
        const userId = String(body.userId || '').trim();

        if (!email && !userId) {
            return res.status(400).json({ success: false, message: 'email or userId is required' });
        }

        await connectMongo();
        const deleteQuery = { $or: [] };
        if (userId) deleteQuery.$or.push({ userId });
        if (email) deleteQuery.$or.push({ email: email.toLowerCase() });

        const result = await User.deleteOne(deleteQuery);
        if (result.deletedCount === 0) {
            return res.status(404).json({ success: false, message: 'User not found in MongoDB' });
        }

        return res.json({
            success: true,
            message: `User account document deleted successfully (${userId || email})`,
        });
    } catch (err) {
        console.error('🔥 Error deleting user account:', err);
        return res.status(500).json({
            success: false,
            message: 'Failed to delete account document',
        });
    }
});

// Reusable helper for full A-to-Z data wipe across MongoDB, Redis, and Firebase
async function executeUserFullWipe({ userId, email, selectedApp }) {
    await connectMongo();

    // 0. If email is not provided, fetch it from MongoDB User document before deletion
    if (!email) {
        try {
            const userDoc = await User.findOne({ userId }).select('email gmail').lean();
            if (userDoc) {
                email = userDoc.email || userDoc.gmail || '';
            }
        } catch (_) { }
    }

    // Safe delete helper so one failing collection cleanup never breaks the entire wipe operation
    const safeDelete = async (model, query) => {
        if (!model) return 0;
        try {
            const res = await model.deleteMany(query);
            return res.deletedCount || 0;
        } catch (e) {
            console.warn(`[WipeData Warning] Cleanup error:`, e.message);
            return 0;
        }
    };

    // 1. Delete main User document
    const userQuery = {
        $or: [
            { userId },
            ...(email ? [{ email }, { gmail: email }] : [{ email: userId }, { gmail: userId }])
        ]
    };
    await User.deleteMany(userQuery);

    // 2. Load all secondary models safely
    let PostbackErrorLogs, UserDailyChallenge, BattleHistory, BattleLeaderboard, BattleLeaderboardHistory, BattleMatch, BattleRoom, BattleSession, GamePlayLogs, PendingReadEarnToken, UsedReadEarnToken;
    try { PostbackErrorLogs = require('../admin/models/postbackErrorLogs'); } catch (_) { }
    try { UserDailyChallenge = require('../admin/models/userDailyChallenge'); } catch (_) { }
    try { BattleHistory = require('../battle-arena/models/battleHistory'); } catch (_) { try { BattleHistory = require('../admin/models/battleHistory'); } catch (_) { } }
    try { BattleLeaderboard = require('../battle-arena/models/battleLeaderboard'); } catch (_) { try { BattleLeaderboard = require('../admin/models/battleLeaderboard'); } catch (_) { } }
    try { BattleLeaderboardHistory = require('../battle-arena/models/battleLeaderboardHistory'); } catch (_) { try { BattleLeaderboardHistory = require('../admin/models/battleLeaderboardHistory'); } catch (_) { } }
    try { BattleMatch = require('../battle-arena/models/battleMatch'); } catch (_) { try { BattleMatch = require('../admin/models/battleMatch'); } catch (_) { } }
    try { BattleRoom = require('../battle-arena/models/battleRoom'); } catch (_) { try { BattleRoom = require('../admin/models/battleRoom'); } catch (_) { } }
    try { BattleSession = require('../battle-arena/models/battleSession'); } catch (_) { }
    try { GamePlayLogs = require('../admin/models/gamePlayLogs'); } catch (_) { }
    try { PendingReadEarnToken = require('../admin/models/pendingReadEarnToken'); } catch (_) { }
    try { UsedReadEarnToken = require('../admin/models/usedReadEarnToken'); } catch (_) { }

    // 3. Delete related transaction, offer, and activity records in parallel safely
    const uidMatch = { $or: [{ userId }, { userEmail: userId }, ...(email ? [{ userEmail: email }, { email }] : [])] };

    await Promise.all([
        safeDelete(RewardHistory, uidMatch),
        safeDelete(RewardRecord, uidMatch),
        safeDelete(PayoutHistory, uidMatch),
        safeDelete(PayoutRecord, uidMatch),
        safeDelete(BlockedHistory, uidMatch),
        safeDelete(SuspiciousActivity, uidMatch),
        safeDelete(ReadEarnLogs, { userId }),
        safeDelete(OfferwallRecord, { userId }),
        safeDelete(SupportRequest, uidMatch),
        safeDelete(PromotionRequest, uidMatch),
        safeDelete(Promoter, uidMatch),
        safeDelete(PostbackLogs, { userId }),
        safeDelete(PostbackErrorLogs, { userId }),
        safeDelete(SuperOfferHistory, uidMatch),
        safeDelete(ScreenshotProof, uidMatch),
        safeDelete(UserDailyChallenge, { userId }),
        safeDelete(DailyEarningSummary, { userId }),
        safeDelete(Leaderboard, { userId }),
        safeDelete(BattleHistory, { userId }),
        safeDelete(BattleLeaderboard, { userId }),
        safeDelete(BattleLeaderboardHistory, { userId }),
        safeDelete(BattleSession, { userId }),
        safeDelete(GamePlayLogs, { userId }),
        safeDelete(PendingReadEarnToken, { userId }),
        safeDelete(UsedReadEarnToken, { userId }),
        safeDelete(BattleRoom, { "players.userId": userId }),
        safeDelete(BattleMatch, {
            $or: [
                { "player1.userId": userId },
                { "player2.userId": userId },
                { "players.userId": userId }
            ]
        })
    ]);

    // 4. Invalidate all Redis user cache entries
    try {
        if (cacheService && cacheService.del) {
            await cacheService.del('user_data_' + userId);
            await cacheService.del('so_user_' + userId);
            if (email) {
                await cacheService.del('user_data_' + email);
                await cacheService.del('so_user_' + email);
            }
        }
    } catch (_) { }

    // 5. Pull user from giveaways
    try {
        await Giveaway.updateMany(
            {},
            {
                $pull: {
                    joinedHistory: { userId },
                    assignedRanks: { userId },
                    winnerRanks: { userId }
                }
            }
        );
    } catch (giveawayErr) {
        console.warn('[WipeData Warning] Giveaway pull error:', giveawayErr.message);
    }

    // 6. Delete Firebase Auth user if Firebase Service Account exists
    let firebaseDeleted = false;
    try {
        if (selectedApp) {
            try {
                const serviceDoc = await FirebaseService.findOne({ appName: selectedApp.toLowerCase() }).lean();
                if (serviceDoc && serviceDoc.serviceAccount) {
                    const adminApp = getOrInitFirebase(serviceDoc.appName || selectedApp, serviceDoc.serviceAccount);
                    if (adminApp) {
                        await adminApp.auth().deleteUser(userId);
                        firebaseDeleted = true;
                        console.log(`[Firebase] User ${userId} auth deleted from ${serviceDoc.appName}`);
                    }
                }
            } catch (err) {
                console.warn(`[Firebase] Failed deleting from selected app ${selectedApp}:`, err.message);
            }
        }

        if (!firebaseDeleted) {
            const allServices = await FirebaseService.find().lean();
            if (allServices && allServices.length > 0) {
                for (const sDoc of allServices) {
                    try {
                        if (sDoc.serviceAccount) {
                            const adminApp = getOrInitFirebase(sDoc.appName || 'default', sDoc.serviceAccount);
                            if (adminApp) {
                                await adminApp.auth().deleteUser(userId);
                                firebaseDeleted = true;
                                console.log(`[Firebase] User ${userId} auth deleted from ${sDoc.appName}`);
                                break;
                            }
                        }
                    } catch (_) { }
                }
            }
        }

        if (!firebaseDeleted) {
            const admin = require('firebase-admin');
            const defaultApp = admin.apps && admin.apps.length ? admin.app() : null;
            if (defaultApp) {
                await defaultApp.auth().deleteUser(userId);
                firebaseDeleted = true;
                console.log(`[Firebase] User ${userId} auth deleted from default app.`);
            }
        }
    } catch (firebaseErr) {
        console.error('⚠️ Firebase auth user deletion error:', firebaseErr.message);
    }

    return { success: true, firebaseDeleted };
}

// WIPE ALL USER DATA
router.post('/wipe-user-data', adminAuth, checkPermission('users'), async (req, res) => {
    try {
        const body = req.body || {};
        const email = String(body.email || '').trim();
        const userId = String(body.userId || '').trim();
        const selectedApp = String(body.selectedApp || body.appName || '').trim();

        if (!userId) {
            return res.status(400).json({ success: false, message: 'userId is required for wiping data' });
        }

        const wipeRes = await executeUserFullWipe({ userId, email, selectedApp });

        return res.json({
            success: true,
            message: `User account (${userId}) and all associated data wiped successfully!${wipeRes.firebaseDeleted ? ' Firebase Auth account deleted.' : ''}`,
        });
    } catch (err) {
        console.error('🔥 Error wiping user data:', err);
        return res.status(500).json({
            success: false,
            message: `Error wiping user data: ${err.message || 'Server error'}`,
        });
    }
});

// BULK ACCOUNT DOC DELETE
router.post('/bulk-delete-users', adminAuth, checkPermission('users'), async (req, res) => {
    try {
        const body = req.body || {};
        const userIds = body.userIds;

        if (!Array.isArray(userIds) || userIds.length === 0) {
            return res.status(400).json({ success: false, message: 'userIds array is required' });
        }

        await connectMongo();
        const result = await User.deleteMany({ userId: { $in: userIds } });

        return res.json({
            success: true,
            message: `Successfully deleted ${result.deletedCount} user accounts`,
        });
    } catch (err) {
        console.error('🔥 Error bulk deleting user accounts:', err);
        return res.status(500).json({
            success: false,
            message: 'Failed to bulk delete account documents',
        });
    }
});

// BLOCK USER
router.post('/block-user', adminAuth, checkPermission('users', 'payouts', 'unusualActivity'), async (req, res) => {
    try {
        const body = req.body || {};
        const email = String(body.email || '').trim();
        const userId = String(body.userId || '').trim();
        const reason = String(body.reason || '').trim();
        const block = normalizeBooleanInput(body.block);

        if (block === null) {
            return res.status(400).json({ success: false, message: `Invalid 'block' value. Must be boolean.` });
        }
        if (!email && !userId) {
            return res.status(400).json({ success: false, message: 'email or userId is required' });
        }

        await connectMongo();
        const query = { $or: [] };
        if (userId) query.$or.push({ userId });
        if (email) query.$or.push({ email: email.toLowerCase() });

        const user = await User.findOne(query);
        if (!user) {
            return res.status(404).json({ success: false, message: 'User not found in MongoDB' });
        }

        user.isBlocked = block;
        user.blocked = block;
        user.blockReason = block ? (reason || 'Blocked by admin') : '';
        user.blockUpdatedAt = new Date();
        await user.save();

        const stateText = block ? 'blocked' : 'unblocked';
        return res.json({ success: true, message: `Account ${stateText} successfully` });
    } catch (err) {
        console.error('❌ Block user Account error:', err);
        return res.status(500).json({ success: false, message: 'Failed to block/unblock account' });
    }
});

// BLOCK PAYOUT
router.post('/block-payout', adminAuth, checkPermission('users', 'payouts', 'unusualActivity'), async (req, res) => {
    try {
        const body = req.body || {};
        const email = String(body.email || '').trim();
        const userId = String(body.userId || '').trim();
        const reason = String(body.reason || '').trim();
        const block = normalizeBooleanInput(body.block);

        if (block === null) {
            return res.status(400).json({ success: false, message: `Invalid 'block' value. Must be boolean.` });
        }
        if (!email && !userId) {
            return res.status(400).json({ success: false, message: 'email or userId is required' });
        }

        await connectMongo();
        const query = { $or: [] };
        if (userId) query.$or.push({ userId });
        if (email) query.$or.push({ email: email.toLowerCase() });

        const user = await User.findOne(query);
        if (!user) {
            return res.status(404).json({ success: false, message: 'User not found in MongoDB' });
        }

        user.payoutBlocked = block;
        user.payoutBlockReason = block ? (reason || 'Payout blocked by admin') : '';
        user.payoutBlockUpdatedAt = new Date();
        await user.save();

        const stateText = block ? 'blocked' : 'unblocked';
        return res.json({ success: true, message: `Payouts ${stateText} successfully` });
    } catch (err) {
        console.error('❌ Block user payout error:', err);
        return res.status(500).json({ success: false, message: 'Failed to block/unblock payouts' });
    }
});

// TOGGLE ACCOUNT DELETED
router.post('/toggle-account-deleted', adminAuth, checkPermission('users'), async (req, res) => {
    try {
        const body = req.body || {};
        const email = String(body.email || '').trim();
        const userId = String(body.userId || '').trim();
        const reason = String(body.reason || '').trim();
        const accountDeleted = normalizeBooleanInput(body.account_deleted);

        if (accountDeleted === null) {
            return res.status(400).json({ success: false, message: `Invalid 'account_deleted' value. Must be boolean.` });
        }
        if (!email && !userId) {
            return res.status(400).json({ success: false, message: 'email or userId is required' });
        }

        await connectMongo();
        const query = { $or: [] };
        if (userId) query.$or.push({ userId });
        if (email) query.$or.push({ email: email.toLowerCase() });

        const user = await User.findOne(query);
        if (!user) {
            return res.status(404).json({ success: false, message: 'User not found in MongoDB' });
        }

        user.account_deleted = accountDeleted;
        user.accountDeletedReason = accountDeleted ? (reason || 'Account deleted flag set by admin') : '';
        user.accountDeletedUpdatedAt = new Date();
        await user.save();

        return res.json({
            success: true,
            message: `account_deleted updated to ${accountDeleted ? 'true' : 'false'} successfully`
        });
    } catch (err) {
        console.error('❌ Toggle account_deleted error:', err);
        return res.status(500).json({ success: false, message: 'Failed to update account_deleted' });
    }
});

// MANAGE WALLET FULL PAGE VIEW
router.get('/manage-wallet', adminAuth, checkPermission('wallet'), async (req, res) => {
    try {
        await connectMongo();
        const firebaseServices = req.firebaseServices || [];
        const activeApp = pickFirebaseService(firebaseServices, req.query.appName) || firebaseServices[0] || {};

        const rawMethods = await WalletCatalog.find({ appName: activeApp.appName }).lean();
        let totalGlobalSuccessAmount = 0;
        try {
            const successTotals = await PayoutRecord.aggregate([
                {
                    $match: {
                        appName: activeApp.appName,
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
            totalGlobalSuccessAmount = Number(successTotals[0]?.totalAmount) || 0;
        } catch (aggErr) {
            console.error('⚠️ Failed to aggregate global instant threshold usage:', aggErr.message);
        }

        const methods = rawMethods.map((method) => {
            const denominations = Array.isArray(method.denominations)
                ? method.denominations.map((d) => ({
                    id: d.denomId,
                    amount: Number(d.amount) || 0,
                    coins: Number(d.coins) || 0,
                    enabled: !!d.enabled,
                    subtitle: d.subtitle || ''
                })).sort((a, b) => a.amount - b.amount)
                : [];
            return {
                id: method.methodId,
                title: method.title || '',
                image: method.image || '',
                symbol: method.symbol || '',
                country: method.country || [],
                ex_country: method.ex_country || [],
                rank: Number(method.rank) || 0,
                enabled: !!method.enabled,
                autoPayment: !!method.autoPayment,
                validators: method.validators || [],
                hints: method.hints || {},
                denominations
            };
        }).sort((a, b) => a.rank - b.rank);

        const defaultRedeemRules = [
            { taskKey: 'super_offer', taskName: 'Super Offer', icon: 'assets/icons/super.png', minCount: 1, errorMessage: 'Please complete super offer for redeem', enabled: true },
            { taskKey: 'daily_challenge', taskName: 'Daily Challenge / Daily Task', icon: 'assets/icons/badge.png', minCount: 1, errorMessage: 'Please complete daily task before redeeming', enabled: false },
            { taskKey: 'battle_arena', taskName: 'Battle Arena (Matches)', icon: 'assets/icons/battles.png', minCount: 1, errorMessage: 'Please play at least 1 match in Battle Arena before redeeming', enabled: false },
            { taskKey: 'read_and_earn', taskName: 'Read & Earn', icon: 'assets/icons/readd.png', minCount: 1, errorMessage: 'Please complete Read & Earn task before redeeming', enabled: false },
            { taskKey: 'watch_earn', taskName: 'Watch & Earn', icon: 'assets/icons/watch video.png', minCount: 1, errorMessage: 'Please complete Watch & Earn task before redeeming', enabled: false },
            { taskKey: 'play_games', taskName: 'Play Games', icon: 'assets/icons/plygames.png', minCount: 1, errorMessage: 'Please play games before redeeming', enabled: false },
            { taskKey: 'arrow_wave', taskName: 'Arrow Wave', icon: 'assets/icons/emoji.png', minCount: 1, errorMessage: 'Please play Arrow Wave game before redeeming', enabled: false },
            { taskKey: 'giveaway', taskName: 'Giveaway Entry', icon: 'assets/icons/givwy.png', minCount: 1, errorMessage: "Please join today's giveaway before redeeming", enabled: false },
            { taskKey: 'offerwall', taskName: 'Offerwall Task', icon: 'assets/icons/pubscale-logo.png', minCount: 1, errorMessage: 'Please complete at least 1 offerwall task before redeeming', enabled: false },
            { taskKey: 'survey', taskName: 'Surveys', icon: 'assets/icons/bitlabs-logo.png', minCount: 1, errorMessage: 'Please complete at least 1 survey before redeeming', enabled: false },
            { taskKey: 'daily_checkin', taskName: 'Daily Check-in', icon: 'assets/icons/clock.png', minCount: 1, errorMessage: 'Please claim daily check-in before redeeming', enabled: false }
        ];

        let appDataDoc = await AppData.findOne({ key: 'appData' }).lean();
        if (!appDataDoc) appDataDoc = await AppData.findOne({ appName: activeApp.appName }).lean() || {};
        const config = appDataDoc?.config || {};
        const dailyMaxPayout = Number(config.dailyMaxPayout !== undefined ? config.dailyMaxPayout : (appDataDoc?.dailyMaxPayout !== undefined ? appDataDoc.dailyMaxPayout : 0));
        const masterForcePendingWithdraw = config.masterForcePendingWithdraw === true;
        const savedInstantThreshold = config.instantThreshold || {};
        const instantThreshold = {
            enabled: savedInstantThreshold.enabled === true,
            limit: Math.max(0, Number(savedInstantThreshold.limit) || 0),
            used: totalGlobalSuccessAmount
        };
        const savedPremiumPay = config.premiumPay || {};
        const premiumPay = {
            enabled: savedPremiumPay.enabled === true,
            minSuccessRedeems: Math.max(1, parseInt(savedPremiumPay.minSuccessRedeems, 10) || 3)
        };

        const savedRedeemCheck = config.redeemCheck || {};
        // If admin has saved rules before, respect their saved list directly so deleted tasks stay deleted
        let rulesToRender;
        if (savedRedeemCheck && Array.isArray(savedRedeemCheck.rules)) {
            rulesToRender = savedRedeemCheck.rules;
        } else {
            // First time load: populate with standard defaults
            rulesToRender = defaultRedeemRules;
        }

        const savedHideDenom = config.hideDenomination || {};
        const hideDenomination = {
            enabled: savedHideDenom.enabled !== undefined ? !!savedHideDenom.enabled : false,
            thresholdPercent: Number(savedHideDenom.thresholdPercent) || 99,
            hideCount: Math.max(1, parseInt(savedHideDenom.hideCount, 10) || 1),
            hideMode: savedHideDenom.hideMode === 'out_of_stock' ? 'out_of_stock' : 'hide',
            redeemCondition: savedHideDenom.redeemCondition || 'always',
            targetRedeemCount: Math.max(0, parseInt(savedHideDenom.targetRedeemCount !== undefined ? savedHideDenom.targetRedeemCount : 1, 10) || 0)
        };

        const redeemCheck = {
            enabled: savedRedeemCheck.enabled !== undefined ? !!savedRedeemCheck.enabled : true,
            rules: rulesToRender
        };

        return res.render('wallet/manage', {
            firebaseServices,
            activeAppName: activeApp.appName || '',
            activePage: 'manage-wallet',
            methods,
            dailyMaxPayout,
            masterForcePendingWithdraw,
            instantThreshold,
            premiumPay,
            redeemCheck,
            hideDenomination,
            photo: req.admin && req.admin.username ? req.admin.username.charAt(0).toUpperCase() : 'A'
        });
    } catch (err) {
        console.error('🔥 Error loading wallet manager page:', err);
        return res.status(500).send('Internal server error');
    }
});

// WALLET: SAVE DAILY MAX PAYOUT & REDEEM CHECK SETTINGS
router.post('/manage-wallet/save-settings', adminAuth, checkPermission('wallet'), async (req, res) => {
    try {
        await connectMongo();
        const { dailyMaxPayout, masterForcePendingWithdraw, instantThreshold, premiumPay, redeemCheck, hideDenomination } = req.body;

        const parsedDailyMax = Math.max(0, parseInt(dailyMaxPayout, 10) || 0);
        const cleanMasterForcePending = Boolean(masterForcePendingWithdraw === true || masterForcePendingWithdraw === 'true');
        const cleanInstantThreshold = {
            enabled: Boolean(instantThreshold && (instantThreshold.enabled === true || instantThreshold.enabled === 'true')),
            limit: Math.max(0, Number(instantThreshold?.limit) || 0)
        };
        const cleanPremiumPay = {
            enabled: Boolean(premiumPay && (premiumPay.enabled === true || premiumPay.enabled === 'true')),
            minSuccessRedeems: Math.max(1, parseInt(premiumPay?.minSuccessRedeems, 10) || 3)
        };

        const cleanRedeemCheck = {
            enabled: Boolean(redeemCheck && (redeemCheck.enabled === true || redeemCheck.enabled === 'true')),
            rules: Array.isArray(redeemCheck?.rules)
                ? redeemCheck.rules.map(r => ({
                    taskKey: String(r.taskKey || '').trim(),
                    taskName: String(r.taskName || r.taskKey || '').trim(),
                    icon: String(r.icon || '').trim(),
                    minCount: Math.max(1, parseInt(r.minCount, 10) || 1),
                    errorMessage: String(r.errorMessage || '').trim() || `Please complete ${r.taskName || r.taskKey} before redeeming`,
                    enabled: Boolean(r.enabled === true || r.enabled === 'true')
                })).filter(r => r.taskKey)
                : []
        };

        const cleanHideDenomination = {
            enabled: Boolean(hideDenomination && (hideDenomination.enabled === true || hideDenomination.enabled === 'true')),
            thresholdPercent: Math.min(100, Math.max(1, parseFloat(hideDenomination?.thresholdPercent) || 99)),
            hideCount: Math.max(1, parseInt(hideDenomination?.hideCount, 10) || 1),
            hideMode: hideDenomination?.hideMode === 'out_of_stock' ? 'out_of_stock' : 'hide',
            redeemCondition: ['always', 'exact_redeems', 'max_redeems', 'min_redeems'].includes(hideDenomination?.redeemCondition)
                ? hideDenomination.redeemCondition
                : 'always',
            targetRedeemCount: Math.max(0, parseInt(hideDenomination?.targetRedeemCount, 10) || 0)
        };

        let appDataDoc = await AppData.findOne({ key: 'appData' });
        const existingConfig = appDataDoc?.config || {};
        const updatedConfig = {
            ...existingConfig,
            dailyMaxPayout: parsedDailyMax,
            masterForcePendingWithdraw: cleanMasterForcePending,
            instantThreshold: cleanInstantThreshold,
            premiumPay: cleanPremiumPay,
            redeemCheck: cleanRedeemCheck,
            hideDenomination: cleanHideDenomination
        };

        await AppData.findOneAndUpdate(
            { key: 'appData' },
            {
                config: updatedConfig,
                dailyMaxPayout: parsedDailyMax,
                updatedAt: new Date()
            },
            { upsert: true }
        );

        await cacheService.del('global:appData');
        try { await cacheService.delPattern('wallet:methods:*'); } catch (_) { }
        try { await cacheService.delPattern('wallet:*'); } catch (_) { }

        return res.json({
            success: true,
            message: 'Payout limits & Redeem Check rules saved successfully',
            dailyMaxPayout: parsedDailyMax,
            masterForcePendingWithdraw: cleanMasterForcePending,
            instantThreshold: cleanInstantThreshold,
            premiumPay: cleanPremiumPay,
            redeemCheck: cleanRedeemCheck,
            hideDenomination: cleanHideDenomination
        });
    } catch (err) {
        console.error('🔥 Error saving wallet payout settings:', err);
        return res.status(500).json({ success: false, message: 'Failed to save settings: ' + err.message });
    }
});

// WALLET CATALOG: GET METHODS + DENOMINATIONS
router.get('/wallet-catalog', adminAuth, checkPermission('wallet'), async (req, res) => {
    try {
        const selectedApp = String(req.query.app || req.query.selectedApp || '').trim();
        if (!selectedApp) {
            return res.status(400).json({ success: false, message: 'App not selected' });
        }

        await connectMongo();
        const rawMethods = await WalletCatalog.find({ appName: selectedApp }).lean();
        const thresholdUsedMap = {};
        try {
            const successTotals = await PayoutRecord.aggregate([
                {
                    $match: {
                        appName: selectedApp,
                        status: { $in: ['success', 'completed', 'processed', 'SUCCESS', 'COMPLETED', 'PROCESSED'] }
                    }
                },
                {
                    $group: {
                        _id: '$methodName',
                        totalAmount: {
                            $sum: {
                                $convert: { input: '$amount', to: 'double', onError: 0, onNull: 0 }
                            }
                        }
                    }
                }
            ]);
            for (const row of successTotals) {
                if (row && row._id) {
                    thresholdUsedMap[String(row._id)] = Number(row.totalAmount) || 0;
                }
            }
        } catch (aggErr) {
            console.error('⚠️ Failed to aggregate instant threshold usage (catalog):', aggErr.message);
        }

        const methods = rawMethods.map((method) => {
            const denominations = Array.isArray(method.denominations)
                ? method.denominations
                    .map((d) => ({
                        id: d.denomId,
                        amount: Number(d.amount) || 0,
                        coins: Number(d.coins) || 0,
                        enabled: !!d.enabled,
                        subtitle: d.subtitle || ''
                    }))
                    .sort((a, b) => a.amount - b.amount)
                : [];

            return {
                id: method.methodId,
                enabled: !!method.enabled,
                symbol: String(method.symbol || '₹'),
                country: Array.isArray(method.country) ? method.country : [],
                ex_country: Array.isArray(method.ex_country) ? method.ex_country : [],
                title: String(method.title || method.methodId),
                rank: Number(method.rank) || 0,
                image: String(method.image || ''),
                validators: Array.isArray(method.validators) ? method.validators : [],
                hints: typeof method.hints === 'object' && method.hints !== null ? method.hints : {},
                autoPayment: !!method.autoPayment,
                instantThresholdEnabled: !!method.instantThresholdEnabled,
                instantThresholdLimit: Number(method.instantThresholdLimit) || 0,
                instantThresholdUsed: Number(thresholdUsedMap[method.methodId] || 0),
                denominations,
            };
        });

        methods.sort((a, b) => a.rank - b.rank || a.id.localeCompare(b.id));

        return res.json({
            success: true,
            app: selectedApp,
            methods,
        });
    } catch (err) {
        console.error('❌ Wallet catalog fetch error:', err);
        return res.status(500).json({
            success: false,
            message: 'Failed to fetch wallet catalog',
        });
    }
});

// WALLET CATALOG: UPDATE METHOD CONFIG
router.post('/wallet-catalog/method', adminAuth, checkPermission('wallet'), async (req, res) => {
    try {
        const body = req.body || {};
        const selectedApp = String(body.selectedApp || '').trim();
        const methodId = String(body.methodId || '').trim();

        if (!selectedApp) {
            return res.status(400).json({ success: false, message: 'App not selected' });
        }

        if (!methodId) {
            return res.status(400).json({ success: false, message: 'methodId is required' });
        }

        const normalized = normalizeWalletMethodUpdates(body);
        if (!normalized.ok) {
            return res.status(400).json({ success: false, message: normalized.message });
        }

        if (!Object.keys(normalized.updates).length) {
            return res.status(400).json({ success: false, message: 'No valid fields to update' });
        }

        await connectMongo();

        let methodDoc = await WalletCatalog.findOne({ appName: selectedApp, methodId });
        if (!methodDoc) {
            methodDoc = await WalletCatalog.findOne({
                appName: { $regex: new RegExp(`^${selectedApp.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}$`, 'i') },
                methodId: { $regex: new RegExp(`^${methodId.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}$`, 'i') }
            });
        }

        if (!methodDoc) {
            const defaultUpdates = {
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
                denominations: []
            };
            const newMethod = new WalletCatalog({
                ...defaultUpdates,
                ...normalized.updates
            });
            await newMethod.save();
        } else {
            await WalletCatalog.updateOne(
                { _id: methodDoc._id },
                { $set: normalized.updates }
            );
        }

        try { await cacheService.delPattern('wallet:methods:*'); } catch (_) { }

        return res.json({
            success: true,
            message: `${methodId} updated successfully`,
        });
    } catch (err) {
        console.error('❌ Wallet method update error:', err);
        return res.status(500).json({
            success: false,
            message: 'Failed to update wallet method',
        });
    }
});

// WALLET CATALOG: DELETE METHOD
router.post('/wallet-catalog/method/delete', adminAuth, checkPermission('wallet'), async (req, res) => {
    try {
        const body = req.body || {};
        const selectedApp = String(body.selectedApp || '').trim();
        const methodId = String(body.methodId || '').trim();

        if (!selectedApp) {
            return res.status(400).json({ success: false, message: 'App not selected' });
        }

        if (!methodId) {
            return res.status(400).json({ success: false, message: 'methodId is required' });
        }

        await connectMongo();
        await WalletCatalog.deleteOne({ appName: selectedApp, methodId });
        try { await cacheService.delPattern('wallet:methods:*'); } catch (_) { }

        return res.json({
            success: true,
            message: `${methodId} deleted successfully`,
        });
    } catch (err) {
        console.error('❌ Wallet method delete error:', err);
        return res.status(500).json({
            success: false,
            message: 'Failed to delete wallet method',
        });
    }
});

// WALLET CATALOG: DUPLICATE METHOD
router.post('/wallet-catalog/method/duplicate', adminAuth, checkPermission('wallet'), async (req, res) => {
    try {
        const body = req.body || {};
        const selectedApp = String(body.selectedApp || '').trim();
        const sourceMethodId = String(body.sourceMethodId || '').trim();
        const targetMethodId = String(body.targetMethodId || '').trim();

        if (!selectedApp) {
            return res.status(400).json({ success: false, message: 'App not selected' });
        }
        if (!sourceMethodId || !targetMethodId) {
            return res.status(400).json({ success: false, message: 'sourceMethodId and targetMethodId are required' });
        }

        await connectMongo();

        const sourceDoc = await WalletCatalog.findOne({ appName: selectedApp, methodId: sourceMethodId }).lean();
        if (!sourceDoc) {
            return res.status(404).json({ success: false, message: 'Source method not found' });
        }

        const targetDoc = await WalletCatalog.findOne({ appName: selectedApp, methodId: targetMethodId });
        if (targetDoc) {
            return res.status(400).json({ success: false, message: `Target method ${targetMethodId} already exists` });
        }

        const newMethod = new WalletCatalog({
            ...sourceDoc,
            _id: undefined,
            appName: selectedApp,
            methodId: targetMethodId,
            title: `${sourceDoc.title || sourceMethodId} (Copy)`,
            denominations: (sourceDoc.denominations || []).map(d => ({
                denomId: `${targetMethodId}_${d.denomId.split('_').slice(1).join('_') || d.amount}`,
                amount: d.amount,
                coins: d.coins,
                enabled: d.enabled
            }))
        });

        await newMethod.save();
        try { await cacheService.delPattern('wallet:methods:*'); } catch (_) { }

        return res.json({
            success: true,
            message: `Method ${sourceMethodId} duplicated to ${targetMethodId} successfully`,
        });
    } catch (err) {
        console.error('❌ Wallet method duplicate error:', err);
        return res.status(500).json({
            success: false,
            message: 'Failed to duplicate wallet method',
        });
    }
});

// WALLET CATALOG: SAVE ALL DENOMINATIONS
router.post('/wallet-catalog/denominations/save-all', adminAuth, checkPermission('wallet'), async (req, res) => {
    try {
        const body = req.body || {};
        const selectedApp = String(body.selectedApp || '').trim();
        const methodId = String(body.methodId || '').trim();
        const denominations = Array.isArray(body.denominations) ? body.denominations : [];

        if (!selectedApp) {
            return res.status(400).json({ success: false, message: 'App not selected' });
        }

        if (!methodId) {
            return res.status(400).json({ success: false, message: 'methodId is required' });
        }

        await connectMongo();

        const methodDoc = await WalletCatalog.findOne({ appName: selectedApp, methodId });
        if (!methodDoc) {
            return res.status(404).json({ success: false, message: 'Wallet method not found' });
        }

        const existingDenoms = methodDoc.denominations || [];
        const denomsMap = {};
        for (const d of existingDenoms) {
            denomsMap[d.denomId] = d;
        }

        for (const item of denominations) {
            const amount = Number(item.amount);
            const coins = Number(item.coins);
            const enabled = normalizeBooleanInput(item.enabled);
            const oldDenominationId = String(item.oldDenominationId || '').trim();

            if (!Number.isFinite(amount) || amount <= 0) {
                return res.status(400).json({ success: false, message: 'amount must be a number > 0' });
            }

            if (!Number.isFinite(coins) || coins <= 0) {
                return res.status(400).json({ success: false, message: 'coins must be a number > 0' });
            }

            if (enabled === null) {
                return res.status(400).json({ success: false, message: 'enabled must be boolean' });
            }

            const parsedAmount = Math.trunc(amount);
            const parsedCoins = Math.trunc(coins);
            const denominationId = `${methodId}_${parsedAmount}`;

            if (oldDenominationId && oldDenominationId !== denominationId) {
                delete denomsMap[oldDenominationId];
            }

            denomsMap[denominationId] = {
                denomId: denominationId,
                amount: parsedAmount,
                coins: parsedCoins,
                enabled,
                subtitle: item.subtitle ? String(item.subtitle).trim() : ''
            };
        }

        methodDoc.denominations = Object.values(denomsMap);
        await methodDoc.save();

        return res.json({
            success: true,
            message: 'All denominations saved successfully',
        });
    } catch (err) {
        console.error('❌ Wallet save-all denominations error:', err);
        return res.status(500).json({
            success: false,
            message: 'Failed to save all denominations',
        });
    }
});

// WALLET CATALOG: ADD/UPDATE/DELETE DENOMINATION
router.post('/wallet-catalog/denomination', adminAuth, checkPermission('wallet'), async (req, res) => {
    try {
        const body = req.body || {};
        const selectedApp = String(body.selectedApp || '').trim();
        const methodId = String(body.methodId || '').trim();
        const oldDenominationId = String(body.oldDenominationId || body.oldId || '').trim();
        const customDenominationId = String(body.denominationId || '').trim();
        const isDelete = body.delete === true || body.action === 'delete';

        if (!selectedApp) {
            return res.status(400).json({ success: false, message: 'App not selected' });
        }

        if (!methodId) {
            return res.status(400).json({ success: false, message: 'methodId is required' });
        }

        await connectMongo();

        let methodDoc = await WalletCatalog.findOne({ appName: selectedApp, methodId });
        if (!methodDoc) {
            methodDoc = await WalletCatalog.findOne({
                appName: { $regex: new RegExp(`^${selectedApp}$`, 'i') },
                methodId: { $regex: new RegExp(`^${methodId}$`, 'i') }
            });
        }

        if (!methodDoc) {
            methodDoc = new WalletCatalog({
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
                denominations: []
            });
            await methodDoc.save();
        }

        if (isDelete) {
            if (!oldDenominationId) {
                return res.status(400).json({ success: false, message: 'Denomination ID is required to delete' });
            }
            methodDoc.denominations = (methodDoc.denominations || []).filter(
                d => d.denomId !== oldDenominationId
            );
            await methodDoc.save();
            return res.json({
                success: true,
                message: 'Denomination deleted successfully'
            });
        }

        const amount = Number(body.amount);
        const coins = Number(body.coins);
        const enabled = body.enabled !== false && String(body.enabled) !== 'false';

        if (!Number.isFinite(amount) || amount <= 0) {
            return res.status(400).json({ success: false, message: 'Amount must be a number > 0' });
        }

        if (!Number.isFinite(coins) || coins <= 0) {
            return res.status(400).json({ success: false, message: 'Coins must be a number > 0' });
        }

        const parsedAmount = Math.trunc(amount);
        const parsedCoins = Math.trunc(coins);
        const denominationId = customDenominationId || `${methodDoc.methodId}_${parsedAmount}`;

        let updatedDenominations = (methodDoc.denominations || []).filter(
            d => d.denomId !== denominationId && (!oldDenominationId || d.denomId !== oldDenominationId)
        );

        updatedDenominations.push({
            denomId: denominationId,
            amount: parsedAmount,
            coins: parsedCoins,
            enabled,
            subtitle: body.subtitle ? String(body.subtitle).trim() : ''
        });

        updatedDenominations.sort((a, b) => a.amount - b.amount);

        methodDoc.denominations = updatedDenominations;
        await methodDoc.save();
        try { await cacheService.delPattern('wallet:methods:*'); } catch (_) { }

        return res.json({
            success: true,
            message: 'Denomination saved successfully',
            denominationId,
            denominations: updatedDenominations
        });
    } catch (err) {
        console.error('❌ Wallet denomination update error:', err);
        return res.status(500).json({
            success: false,
            message: err.message || 'Failed to save denomination',
        });
    }
});

// API INTEGRATIONS HUB PAGE & KEY CRUD
router.get('/api-integrations', adminAuth, async (req, res) => {
    try {
        await connectMongo();
        const DeveloperApiKey = require('../admin/models/developerApiKey');
        const firebaseServices = req.firebaseServices || [];
        const activeApp = pickFirebaseService(firebaseServices, req.query.appName) || firebaseServices[0] || {};

        const apiKeys = await DeveloperApiKey.find({}).sort({ createdAt: -1 }).lean();

        res.render('api-integrations/manage', {
            firebaseServices,
            activeAppName: activeApp.appName,
            activePage: 'api-integrations',
            photo: req.admin && req.admin.username ? req.admin.username.charAt(0).toUpperCase() : 'A',
            admin: req.admin,
            apiKeys: apiKeys || []
        });
    } catch (err) {
        console.error('❌ Error rendering API Integrations:', err);
        res.status(500).send('Internal Server Error');
    }
});

const VALID_INTEGRATION_SCOPES = [
    'tasks_read', 'tasks_create', 'tasks_update', 'tasks_delete', 'tasks_manage',
    'read_earn_manage', 'giveaways_manage', 'promo_codes_manage', 'referral_codes_manage',
    'app_analytics', 'user_data', 'payout_history', 'reward_history',
    'offerwall_history', 'super_offer_history', 'battle_arena_stats',
    'coins_deduct', 'coins_credit', 'coins_manage', 'wallet_manage', '*'
];

function resolveIntegrationScopes(scopes) {
    let rawScopes = Array.isArray(scopes) ? scopes : (scopes ? [scopes] : []);
    if (rawScopes.includes('tasks_manage')) {
        rawScopes = [...new Set([...rawScopes, 'tasks_read', 'tasks_create', 'tasks_update', 'tasks_delete'])];
    }
    if (rawScopes.includes('coins_manage')) {
        rawScopes = [...new Set([...rawScopes, 'coins_deduct', 'coins_credit'])];
    }
    return rawScopes.filter(s => VALID_INTEGRATION_SCOPES.includes(s));
}

router.post('/api-integrations/key/add', adminAuth, async (req, res) => {
    try {
        await connectMongo();
        const crypto = require('crypto');
        const DeveloperApiKey = require('../admin/models/developerApiKey');
        const { name, scopes, allowedIps: rawAllowedIps } = req.body;

        if (!name) {
            return res.status(400).json({ success: false, message: 'Name is required' });
        }

        const filteredScopes = resolveIntegrationScopes(scopes);
        if (filteredScopes.length === 0) {
            return res.status(400).json({ success: false, message: 'At least one valid scope is required' });
        }

        let allowedIps = [];
        if (rawAllowedIps) {
            if (Array.isArray(rawAllowedIps)) {
                allowedIps = rawAllowedIps.map(s => String(s).trim()).filter(Boolean);
            } else if (typeof rawAllowedIps === 'string') {
                allowedIps = rawAllowedIps.split(/[\n,]+/).map(s => s.trim()).filter(Boolean);
            }
        }

        const secureKey = 'op_sec_' + crypto.randomBytes(24).toString('hex');

        const newKey = new DeveloperApiKey({
            name: name.trim(),
            apiKey: secureKey,
            scopes: filteredScopes,
            allowedIps: allowedIps,
            isActive: true
        });
        await newKey.save();

        return res.json({ success: true, message: 'API Key generated successfully' });
    } catch (err) {
        console.error('❌ Error generating developer API key:', err);
        return res.status(500).json({ success: false, message: 'Internal Server Error' });
    }
});

router.post('/api-integrations/key/delete/:id', adminAuth, async (req, res) => {
    try {
        await connectMongo();
        const DeveloperApiKey = require('../admin/models/developerApiKey');
        const { id } = req.params;

        await DeveloperApiKey.findByIdAndDelete(id);
        return res.json({ success: true, message: 'API Key deleted successfully' });
    } catch (err) {
        console.error('❌ Error deleting developer API key:', err);
        return res.status(500).json({ success: false, message: 'Internal Server Error' });
    }
});

router.post('/api-integrations/key/update/:id', adminAuth, async (req, res) => {
    try {
        await connectMongo();
        const DeveloperApiKey = require('../admin/models/developerApiKey');
        const { id } = req.params;
        const { name, scopes, allowedIps: rawAllowedIps } = req.body;

        const keyDoc = await DeveloperApiKey.findById(id);
        if (!keyDoc) {
            return res.status(404).json({ success: false, message: 'API Key not found' });
        }

        if (name && typeof name === 'string' && name.trim()) {
            keyDoc.name = name.trim();
        }

        const filteredScopes = resolveIntegrationScopes(scopes);

        if (filteredScopes.length === 0) {
            return res.status(400).json({ success: false, message: 'At least one valid scope is required' });
        }

        keyDoc.scopes = filteredScopes;

        if (rawAllowedIps !== undefined) {
            let allowedIps = [];
            if (Array.isArray(rawAllowedIps)) {
                allowedIps = rawAllowedIps.map(s => String(s).trim()).filter(Boolean);
            } else if (typeof rawAllowedIps === 'string') {
                allowedIps = rawAllowedIps.split(/[\n,]+/).map(s => s.trim()).filter(Boolean);
            }
            keyDoc.allowedIps = allowedIps;
        }

        await keyDoc.save();

        return res.json({ success: true, message: 'API Key scopes updated successfully' });
    } catch (err) {
        console.error('❌ Error updating developer API key:', err);
        return res.status(500).json({ success: false, message: 'Internal Server Error' });
    }
});

router.post('/api-integrations/key/toggle/:id', adminAuth, async (req, res) => {
    try {
        await connectMongo();
        const DeveloperApiKey = require('../admin/models/developerApiKey');
        const { id } = req.params;

        const keyDoc = await DeveloperApiKey.findById(id);
        if (!keyDoc) {
            return res.status(404).json({ success: false, message: 'API Key not found' });
        }

        keyDoc.isActive = !keyDoc.isActive;
        await keyDoc.save();

        return res.json({ success: true, message: 'API Key status updated', isActive: keyDoc.isActive });
    } catch (err) {
        console.error('❌ Error toggling API key:', err);
        return res.status(500).json({ success: false, message: 'Internal Server Error' });
    }
});

// CPA & DIRECT ADVERTISER POSTBACK DOCUMENTATION PAGE
router.get(['/cpa-docs', '/cpa-postback-docs'], adminAuth, async (req, res) => {
    try {
        await connectMongo();
        const firebaseServices = req.firebaseServices || [];
        const activeApp = pickFirebaseService(firebaseServices, req.query.appName) || firebaseServices[0] || {};
        const DailyTask = require('../admin/models/dailyTask');
        const dailyTasks = await DailyTask.find({ offerType: { $ne: 'WatchEarn' } }).select('offerId offerName secretKey events packageEnabled timerEnabled payout createdAt').sort({ createdAt: -1 }).lean();

        // Load Offerwall & Survey configurations
        const offersDoc = await OffersSettings.findOne({ key: 'offersSettings' }).lean();
        const rawOffers = offersDoc?.config || {};
        const resolvedOffers = resolveOfferwallEnvFallbacks(rawOffers);

        // Determine public API / Postback base URL (Default: https://gamedost.zodplaygames.com)
        let baseUrl = 'https://gamedost.zodplaygames.com';
        if (process.env.PUBLIC_API_URL) {
            baseUrl = process.env.PUBLIC_API_URL;
        } else if (req.query.baseUrl) {
            baseUrl = req.query.baseUrl;
        }

        res.render('cpa-docs/index', {
            firebaseServices,
            activeAppName: activeApp.appName || 'gamedost',
            activePage: 'cpa-docs',
            photo: req.admin && req.admin.username ? req.admin.username.charAt(0).toUpperCase() : 'A',
            admin: req.admin,
            dailyTasks: dailyTasks || [],
            offersSettings: resolvedOffers || {},
            baseUrl: baseUrl
        });
    } catch (err) {
        console.error('❌ Error rendering CPA Docs:', err);
        res.status(500).send('Internal Server Error');
    }
});

// CPA POSTBACK HANDLER (Direct Advertisers & Live Tester)
router.all('/cpa-postback', async (req, res) => {
    const params = { ...req.query, ...req.body };
    const userId = String(params.userId || params.user_id || params.subId || params.sub_id || '').trim();
    const appName = String(params.appName || params.app_name || params.app || 'gamedost').trim();
    const offerId = String(params.offerId || params.offer_id || '').trim();
    const secret = String(params.secret || params.secretKey || params.secret_key || '').trim();
    const eventId = String(params.eventId || params.event_id || params.eventID || params.eventid || '').trim();

    console.log("CPA Postback Received in adminRoutes:", { userId, appName, offerId, secret, eventId });

    if (!userId || !offerId) {
        return res.status(400).send('0');
    }
    if (!secret) {
        return res.status(401).send('0');
    }

    try {
        await connectMongo();
        const DailyTask = require('../admin/models/dailyTask');
        const { handleDailyTaskPostback } = require('../admin/middlewares/daily-task-postback');

        const offer = await DailyTask.findOne({ offerId }).lean();
        if (!offer) {
            console.warn(`❌ Offer not found in CPA postback: ${offerId}`);
            return res.status(404).send('0');
        }

        const taskSecret = offer.secretKey;
        if (!taskSecret || secret !== taskSecret) {
            console.warn(`❌ Invalid secret key for offer: ${offerId}`);
            return res.status(401).send('0');
        }

        return handleDailyTaskPostback({
            appName: appName.toLowerCase().replace(/\s/g, '').trim(),
            userId: userId,
            offerId: offerId,
            userEmail: '',
            query: params,
            res: res,
            userGaid: '',
            eventId: eventId,
        });
    } catch (error) {
        console.error("❌ CPA Postback execution error in adminRoutes:", error);
        return res.status(500).send('0');
    }
});

// S2S DEVELOPER SETTINGS PAGE (Callbacks & Postbacks)
// Helper function for exact IST (UTC+5:30) date boundaries
function getIstBounds() {
    const now = new Date();
    const istString = now.toLocaleString('en-US', { timeZone: 'Asia/Kolkata' });
    const istDate = new Date(istString);

    const year = istDate.getFullYear();
    const month = istDate.getMonth();
    const day = istDate.getDate();

    const todayStart = new Date(Date.UTC(year, month, day, 0, 0, 0) - (5.5 * 3600 * 1000));
    const todayEnd = new Date(Date.UTC(year, month, day, 23, 59, 59, 999) - (5.5 * 3600 * 1000));

    const yesterdayStart = new Date(todayStart.getTime() - (24 * 3600 * 1000));
    const yesterdayEnd = new Date(todayStart.getTime() - 1);

    const last7Start = new Date(todayStart.getTime() - (6 * 24 * 3600 * 1000));
    const last30Start = new Date(todayStart.getTime() - (29 * 24 * 3600 * 1000));

    return { now, todayStart, todayEnd, yesterdayStart, yesterdayEnd, last7Start, last30Start };
}

router.get('/s2s-postbacks', adminAuth, async (req, res) => {
    try {
        await connectMongo();
        const firebaseServices = req.firebaseServices || [];
        const activeApp = pickFirebaseService(firebaseServices, req.query.appName) || firebaseServices[0] || {};

        const IncomingPromo = require('../admin/models/incomingPromo');
        const PublisherPostback = require('../admin/models/publisherPostback');
        const TrackerClick = require('../admin/models/trackerClick');
        const DailyTask = require('../admin/models/dailyTask');
        const ReadEarn = require('../admin/models/readEarn');
        const PlayGames = require('../admin/models/playGames');
        const PostbackLog = require('../admin/models/postbackLogs');

        const { todayStart, todayEnd, yesterdayStart, yesterdayEnd } = getIstBounds();

        const incomingBaseQuery = {
            $or: [
                { txnId: /^promo_/i },
                { 'payload.tracker_code': { $exists: true } },
                { 'payload.event': { $exists: true } }
            ]
        };

        const outgoingBaseQuery = {
            $or: [
                { txnId: /^out_/i },
                { 'payload.publisherRef': { $exists: true } }
            ]
        };

        // Fetch configurations, clicks, and initial stats in parallel
        const [
            incomingPromos,
            publisherPostbacks,
            trackerClicks,
            dailyTasks,
            readEarnDocs,
            playGamesDocs,
            incomingTotalConv,
            incomingFailed,
            incomingTodayCoinsAgg,
            incomingYestCoinsAgg,
            incomingTotalCoinsAgg,
            incomingLogs,
            outgoingTotalDisp,
            outgoingSuccessDisp,
            outgoingFailedDisp,
            outgoingTodayCoinsAgg,
            outgoingYestCoinsAgg,
            outgoingTotalCoinsAgg,
            outgoingLogs
        ] = await Promise.all([
            IncomingPromo.find({}).lean(),
            PublisherPostback.find({}).lean(),
            TrackerClick.find({}).sort({ createdAt: -1 }).limit(100).lean(),
            DailyTask.find({ offerType: { $ne: 'WatchEarn' } }).select('offerId offerName').lean(),
            ReadEarn.find({}).lean(),
            PlayGames.find({}).select('_id name title').lean(),

            // Incoming Stats
            PostbackLog.countDocuments({ ...incomingBaseQuery, status: { $in: ['credited', 'alreadyProcessed'] } }),
            PostbackLog.countDocuments({ ...incomingBaseQuery, status: 'failed' }),
            PostbackLog.aggregate([
                { $match: { ...incomingBaseQuery, status: 'credited', createdAt: { $gte: todayStart, $lte: todayEnd } } },
                { $group: { _id: null, total: { $sum: '$payout' } } }
            ]),
            PostbackLog.aggregate([
                { $match: { ...incomingBaseQuery, status: 'credited', createdAt: { $gte: yesterdayStart, $lte: yesterdayEnd } } },
                { $group: { _id: null, total: { $sum: '$payout' } } }
            ]),
            PostbackLog.aggregate([
                { $match: { ...incomingBaseQuery, status: 'credited' } },
                { $group: { _id: null, total: { $sum: '$payout' } } }
            ]),
            PostbackLog.find(incomingBaseQuery).sort({ createdAt: -1 }).limit(50).lean(),

            // Outgoing Stats
            PostbackLog.countDocuments(outgoingBaseQuery),
            PostbackLog.countDocuments({
                ...outgoingBaseQuery,
                $or: [{ status: 'sent' }, { responseStatus: { $gte: 200, $lt: 300 } }, { postbackResponseCode: { $gte: 200, $lt: 300 } }]
            }),
            PostbackLog.countDocuments({
                ...outgoingBaseQuery,
                $or: [{ status: 'failed' }, { responseStatus: { $gte: 400 } }, { postbackResponseCode: { $gte: 400 } }]
            }),
            PostbackLog.aggregate([
                {
                    $match: {
                        ...outgoingBaseQuery,
                        $or: [{ status: 'sent' }, { responseStatus: { $gte: 200, $lt: 300 } }, { postbackResponseCode: { $gte: 200, $lt: 300 } }],
                        createdAt: { $gte: todayStart, $lte: todayEnd }
                    }
                },
                { $group: { _id: null, total: { $sum: '$payout' } } }
            ]),
            PostbackLog.aggregate([
                {
                    $match: {
                        ...outgoingBaseQuery,
                        $or: [{ status: 'sent' }, { responseStatus: { $gte: 200, $lt: 300 } }, { postbackResponseCode: { $gte: 200, $lt: 300 } }],
                        createdAt: { $gte: yesterdayStart, $lte: yesterdayEnd }
                    }
                },
                { $group: { _id: null, total: { $sum: '$payout' } } }
            ]),
            PostbackLog.aggregate([
                {
                    $match: {
                        ...outgoingBaseQuery,
                        $or: [{ status: 'sent' }, { responseStatus: { $gte: 200, $lt: 300 } }, { postbackResponseCode: { $gte: 200, $lt: 300 } }]
                    }
                },
                { $group: { _id: null, total: { $sum: '$payout' } } }
            ]),
            PostbackLog.find(outgoingBaseQuery).sort({ createdAt: -1 }).limit(50).lean()
        ]);

        const incomingStats = {
            totalConversions: incomingTotalConv || 0,
            failedRequests: incomingFailed || 0,
            todayCoins: (incomingTodayCoinsAgg[0] && incomingTodayCoinsAgg[0].total) || 0,
            yesterdayCoins: (incomingYestCoinsAgg[0] && incomingYestCoinsAgg[0].total) || 0,
            totalCoins: (incomingTotalCoinsAgg[0] && incomingTotalCoinsAgg[0].total) || 0
        };

        const outgoingStats = {
            totalDispatches: outgoingTotalDisp || 0,
            successDispatches: outgoingSuccessDisp || 0,
            failedDispatches: outgoingFailedDisp || 0,
            todayCoins: (outgoingTodayCoinsAgg[0] && outgoingTodayCoinsAgg[0].total) || 0,
            yesterdayCoins: (outgoingYestCoinsAgg[0] && outgoingYestCoinsAgg[0].total) || 0,
            totalCoins: (outgoingTotalCoinsAgg[0] && outgoingTotalCoinsAgg[0].total) || 0
        };

        const readEarnTasks = [];
        (readEarnDocs || []).forEach(doc => {
            if (doc.urlsList && Array.isArray(doc.urlsList)) {
                doc.urlsList.forEach(item => {
                    readEarnTasks.push({
                        offerId: String(item._id),
                        offerName: `Read: ${item.url}`
                    });
                });
            }
        });

        const playGamesTasks = (playGamesDocs || []).map(g => ({
            offerId: String(g._id),
            offerName: `Play: ${g.title || g.name || 'Unnamed Game'}`
        }));

        res.render('s2s-postbacks/manage', {
            firebaseServices,
            activeAppName: activeApp.appName,
            activePage: 's2s-postbacks',
            photo: req.admin && req.admin.username ? req.admin.username.charAt(0).toUpperCase() : 'A',
            admin: req.admin,
            incomingPromos: incomingPromos || [],
            publisherPostbacks: publisherPostbacks || [],
            trackerClicks: trackerClicks || [],
            dailyTasks: dailyTasks || [],
            readEarnTasks,
            playGamesTasks,
            ownPackageId: process.env.PACKAGE_NAME || 'com.gamedost.game',
            incomingStats,
            outgoingStats,
            incomingLogs: incomingLogs || [],
            outgoingLogs: outgoingLogs || []
        });
    } catch (err) {
        console.error('❌ Error rendering S2S Settings:', err);
        res.status(500).send('Internal Server Error');
    }
});

// S2S AJAX: Incoming Promo Stats & Filterable Logs
router.get('/s2s-postbacks/incoming/ajax', adminAuth, async (req, res) => {
    try {
        await connectMongo();
        const PostbackLog = require('../admin/models/postbackLogs');
        const { search, tracker, event, status, quick, from, to, page, limit } = req.query;

        const query = {
            $or: [
                { txnId: /^promo_/i },
                { 'payload.tracker_code': { $exists: true } },
                { 'payload.event': { $exists: true } }
            ]
        };

        if (tracker && tracker.trim() !== '') {
            query['$and'] = query['$and'] || [];
            query['$and'].push({
                $or: [
                    { offerId: { $regex: new RegExp('^' + tracker.trim() + '$', 'i') } },
                    { 'payload.tracker_code': { $regex: new RegExp('^' + tracker.trim() + '$', 'i') } },
                    { 'payload.tracker': { $regex: new RegExp('^' + tracker.trim() + '$', 'i') } },
                    { txnId: { $regex: new RegExp('^promo_' + tracker.trim() + '_', 'i') } }
                ]
            });
        }

        if (event && event.trim() !== '') {
            query['$and'] = query['$and'] || [];
            query['$and'].push({
                $or: [
                    { eventId: { $regex: new RegExp(event.trim(), 'i') } },
                    { 'payload.event': { $regex: new RegExp(event.trim(), 'i') } },
                    { txnId: { $regex: new RegExp('_' + event.trim() + '$', 'i') } }
                ]
            });
        }

        if (status && status.trim() !== '') {
            if (status === 'credited' || status === 'success') {
                query.status = { $in: ['credited', 'alreadyProcessed'] };
            } else if (status === 'failed') {
                query.status = 'failed';
            } else if (status === 'alreadyProcessed') {
                query.status = 'alreadyProcessed';
            }
        }

        if (search && search.trim() !== '') {
            const cleanSearch = search.trim();
            query['$and'] = query['$and'] || [];
            query['$and'].push({
                $or: [
                    { userId: { $regex: new RegExp(cleanSearch, 'i') } },
                    { userEmail: { $regex: new RegExp(cleanSearch, 'i') } },
                    { txnId: { $regex: new RegExp(cleanSearch, 'i') } },
                    { 'payload.user_id': { $regex: new RegExp(cleanSearch, 'i') } }
                ]
            });
        }

        const { todayStart, todayEnd, yesterdayStart, yesterdayEnd, last7Start } = getIstBounds();

        if (quick === 'today') {
            query.createdAt = { $gte: todayStart, $lte: todayEnd };
        } else if (quick === 'yesterday') {
            query.createdAt = { $gte: yesterdayStart, $lte: yesterdayEnd };
        } else if (quick === 'last7') {
            query.createdAt = { $gte: last7Start };
        } else if (from || to) {
            query.createdAt = {};
            if (from) {
                const fDate = new Date(from);
                fDate.setHours(0, 0, 0, 0);
                query.createdAt.$gte = fDate;
            }
            if (to) {
                const tDate = new Date(to);
                tDate.setHours(23, 59, 59, 999);
                query.createdAt.$lte = tDate;
            }
        }

        const pageNum = parseInt(page, 10) || 1;
        const pageSize = parseInt(limit, 10) || 50;
        const skip = (pageNum - 1) * pageSize;

        const incomingBaseQuery = {
            $or: [
                { txnId: /^promo_/i },
                { 'payload.tracker_code': { $exists: true } },
                { 'payload.event': { $exists: true } }
            ]
        };

        const [
            totalCount,
            logs,
            incomingTotalConv,
            incomingFailed,
            incomingTodayCoinsAgg,
            incomingYestCoinsAgg,
            incomingTotalCoinsAgg
        ] = await Promise.all([
            PostbackLog.countDocuments(query),
            PostbackLog.find(query).sort({ createdAt: -1 }).skip(skip).limit(pageSize).lean(),
            PostbackLog.countDocuments({ ...incomingBaseQuery, status: { $in: ['credited', 'alreadyProcessed'] } }),
            PostbackLog.countDocuments({ ...incomingBaseQuery, status: 'failed' }),
            PostbackLog.aggregate([
                { $match: { ...incomingBaseQuery, status: 'credited', createdAt: { $gte: todayStart, $lte: todayEnd } } },
                { $group: { _id: null, total: { $sum: '$payout' } } }
            ]),
            PostbackLog.aggregate([
                { $match: { ...incomingBaseQuery, status: 'credited', createdAt: { $gte: yesterdayStart, $lte: yesterdayEnd } } },
                { $group: { _id: null, total: { $sum: '$payout' } } }
            ]),
            PostbackLog.aggregate([
                { $match: { ...incomingBaseQuery, status: 'credited' } },
                { $group: { _id: null, total: { $sum: '$payout' } } }
            ])
        ]);

        return res.json({
            success: true,
            summary: {
                totalConversions: incomingTotalConv || 0,
                failedRequests: incomingFailed || 0,
                todayCoins: (incomingTodayCoinsAgg[0] && incomingTodayCoinsAgg[0].total) || 0,
                yesterdayCoins: (incomingYestCoinsAgg[0] && incomingYestCoinsAgg[0].total) || 0,
                totalCoins: (incomingTotalCoinsAgg[0] && incomingTotalCoinsAgg[0].total) || 0
            },
            logs: logs || [],
            totalCount,
            page: pageNum,
            totalPages: Math.ceil(totalCount / pageSize) || 1
        });
    } catch (err) {
        console.error('❌ Error in /s2s-postbacks/incoming/ajax:', err);
        return res.status(500).json({ success: false, message: 'Internal Server Error' });
    }
});

// S2S AJAX: Outgoing Publisher Postbacks Stats & Filterable Logs
router.get('/s2s-postbacks/outgoing/ajax', adminAuth, async (req, res) => {
    try {
        await connectMongo();
        const PostbackLog = require('../admin/models/postbackLogs');
        const { search, referCode, offerId, status, quick, from, to, page, limit } = req.query;

        const query = {
            $or: [
                { txnId: /^out_/i },
                { 'payload.publisherRef': { $exists: true } }
            ]
        };

        if (referCode && referCode.trim() !== '') {
            query['$and'] = query['$and'] || [];
            query['$and'].push({
                $or: [
                    { 'payload.publisherRef': { $regex: new RegExp('^' + referCode.trim() + '$', 'i') } }
                ]
            });
        }

        if (offerId && offerId.trim() !== '') {
            query['$and'] = query['$and'] || [];
            query['$and'].push({
                $or: [
                    { offerId: { $regex: new RegExp(offerId.trim(), 'i') } },
                    { eventId: { $regex: new RegExp(offerId.trim(), 'i') } }
                ]
            });
        }

        if (status && status.trim() !== '') {
            if (status === 'sent' || status === 'success') {
                query['$and'] = query['$and'] || [];
                query['$and'].push({
                    $or: [
                        { status: 'sent' },
                        { responseStatus: { $gte: 200, $lt: 300 } },
                        { postbackResponseCode: { $gte: 200, $lt: 300 } }
                    ]
                });
            } else if (status === 'failed') {
                query['$and'] = query['$and'] || [];
                query['$and'].push({
                    $or: [
                        { status: 'failed' },
                        { responseStatus: { $gte: 400 } },
                        { postbackResponseCode: { $gte: 400 } }
                    ]
                });
            }
        }

        if (search && search.trim() !== '') {
            const cleanSearch = search.trim();
            query['$and'] = query['$and'] || [];
            query['$and'].push({
                $or: [
                    { userId: { $regex: new RegExp(cleanSearch, 'i') } },
                    { 'payload.publisherUid': { $regex: new RegExp(cleanSearch, 'i') } },
                    { userGaid: { $regex: new RegExp(cleanSearch, 'i') } },
                    { 'payload.gaid': { $regex: new RegExp(cleanSearch, 'i') } },
                    { txnId: { $regex: new RegExp(cleanSearch, 'i') } }
                ]
            });
        }

        const { todayStart, todayEnd, yesterdayStart, yesterdayEnd, last7Start } = getIstBounds();

        if (quick === 'today') {
            query.createdAt = { $gte: todayStart, $lte: todayEnd };
        } else if (quick === 'yesterday') {
            query.createdAt = { $gte: yesterdayStart, $lte: yesterdayEnd };
        } else if (quick === 'last7') {
            query.createdAt = { $gte: last7Start };
        } else if (from || to) {
            query.createdAt = {};
            if (from) {
                const fDate = new Date(from);
                fDate.setHours(0, 0, 0, 0);
                query.createdAt.$gte = fDate;
            }
            if (to) {
                const tDate = new Date(to);
                tDate.setHours(23, 59, 59, 999);
                query.createdAt.$lte = tDate;
            }
        }

        const pageNum = parseInt(page, 10) || 1;
        const pageSize = parseInt(limit, 10) || 50;
        const skip = (pageNum - 1) * pageSize;

        const outgoingBaseQuery = {
            $or: [
                { txnId: /^out_/i },
                { 'payload.publisherRef': { $exists: true } }
            ]
        };

        const [
            totalCount,
            logs,
            outgoingTotalDisp,
            outgoingSuccessDisp,
            outgoingFailedDisp,
            outgoingTodayCoinsAgg,
            outgoingYestCoinsAgg,
            outgoingTotalCoinsAgg
        ] = await Promise.all([
            PostbackLog.countDocuments(query),
            PostbackLog.find(query).sort({ createdAt: -1 }).skip(skip).limit(pageSize).lean(),
            PostbackLog.countDocuments(outgoingBaseQuery),
            PostbackLog.countDocuments({
                ...outgoingBaseQuery,
                $or: [{ status: 'sent' }, { responseStatus: { $gte: 200, $lt: 300 } }, { postbackResponseCode: { $gte: 200, $lt: 300 } }]
            }),
            PostbackLog.countDocuments({
                ...outgoingBaseQuery,
                $or: [{ status: 'failed' }, { responseStatus: { $gte: 400 } }, { postbackResponseCode: { $gte: 400 } }]
            }),
            PostbackLog.aggregate([
                {
                    $match: {
                        ...outgoingBaseQuery,
                        $or: [{ status: 'sent' }, { responseStatus: { $gte: 200, $lt: 300 } }, { postbackResponseCode: { $gte: 200, $lt: 300 } }],
                        createdAt: { $gte: todayStart, $lte: todayEnd }
                    }
                },
                { $group: { _id: null, total: { $sum: '$payout' } } }
            ]),
            PostbackLog.aggregate([
                {
                    $match: {
                        ...outgoingBaseQuery,
                        $or: [{ status: 'sent' }, { responseStatus: { $gte: 200, $lt: 300 } }, { postbackResponseCode: { $gte: 200, $lt: 300 } }],
                        createdAt: { $gte: yesterdayStart, $lte: yesterdayEnd }
                    }
                },
                { $group: { _id: null, total: { $sum: '$payout' } } }
            ]),
            PostbackLog.aggregate([
                {
                    $match: {
                        ...outgoingBaseQuery,
                        $or: [{ status: 'sent' }, { responseStatus: { $gte: 200, $lt: 300 } }, { postbackResponseCode: { $gte: 200, $lt: 300 } }]
                    }
                },
                { $group: { _id: null, total: { $sum: '$payout' } } }
            ])
        ]);

        return res.json({
            success: true,
            summary: {
                totalDispatches: outgoingTotalDisp || 0,
                successDispatches: outgoingSuccessDisp || 0,
                failedDispatches: outgoingFailedDisp || 0,
                todayCoins: (outgoingTodayCoinsAgg[0] && outgoingTodayCoinsAgg[0].total) || 0,
                yesterdayCoins: (outgoingYestCoinsAgg[0] && outgoingYestCoinsAgg[0].total) || 0,
                totalCoins: (outgoingTotalCoinsAgg[0] && outgoingTotalCoinsAgg[0].total) || 0
            },
            logs: logs || [],
            totalCount,
            page: pageNum,
            totalPages: Math.ceil(totalCount / pageSize) || 1
        });
    } catch (err) {
        console.error('❌ Error in /s2s-postbacks/outgoing/ajax:', err);
        return res.status(500).json({ success: false, message: 'Internal Server Error' });
    }
});

// S2S Clear Incoming Promo Logs by Filter/Range
router.post('/s2s-postbacks/incoming/clear-range', adminAuth, async (req, res) => {
    try {
        await connectMongo();
        const PostbackLog = require('../admin/models/postbackLogs');
        const { from, to, tracker } = req.body;

        const query = {
            $or: [
                { txnId: /^promo_/i },
                { 'payload.tracker_code': { $exists: true } },
                { 'payload.event': { $exists: true } }
            ]
        };

        if (tracker && tracker.trim() !== '') {
            query['$and'] = query['$and'] || [];
            query['$and'].push({
                $or: [
                    { offerId: tracker.trim() },
                    { 'payload.tracker_code': tracker.trim() }
                ]
            });
        }

        if (from || to) {
            query.createdAt = {};
            if (from) {
                const fDate = new Date(from);
                fDate.setHours(0, 0, 0, 0);
                query.createdAt.$gte = fDate;
            }
            if (to) {
                const tDate = new Date(to);
                tDate.setHours(23, 59, 59, 999);
                query.createdAt.$lte = tDate;
            }
        }

        const result = await PostbackLog.deleteMany(query);
        return res.json({ success: true, message: `Cleared ${result.deletedCount || 0} incoming promo logs.` });
    } catch (err) {
        console.error('❌ Error clearing incoming logs:', err);
        return res.status(500).json({ success: false, message: 'Internal Server Error' });
    }
});

// S2S Clear All Incoming Promo Logs
router.post('/s2s-postbacks/incoming/clear-all', adminAuth, async (req, res) => {
    try {
        await connectMongo();
        const PostbackLog = require('../admin/models/postbackLogs');
        const result = await PostbackLog.deleteMany({
            $or: [
                { txnId: /^promo_/i },
                { 'payload.tracker_code': { $exists: true } },
                { 'payload.event': { $exists: true } }
            ]
        });
        return res.json({ success: true, message: `All ${result.deletedCount || 0} incoming promo logs cleared.` });
    } catch (err) {
        console.error('❌ Error clearing all incoming logs:', err);
        return res.status(500).json({ success: false, message: 'Internal Server Error' });
    }
});

// S2S Clear Outgoing Publisher Logs by Filter/Range
router.post('/s2s-postbacks/outgoing/clear-range', adminAuth, async (req, res) => {
    try {
        await connectMongo();
        const PostbackLog = require('../admin/models/postbackLogs');
        const { from, to, referCode } = req.body;

        const query = {
            $or: [
                { txnId: /^out_/i },
                { 'payload.publisherRef': { $exists: true } }
            ]
        };

        if (referCode && referCode.trim() !== '') {
            query['payload.publisherRef'] = referCode.trim();
        }

        if (from || to) {
            query.createdAt = {};
            if (from) {
                const fDate = new Date(from);
                fDate.setHours(0, 0, 0, 0);
                query.createdAt.$gte = fDate;
            }
            if (to) {
                const tDate = new Date(to);
                tDate.setHours(23, 59, 59, 999);
                query.createdAt.$lte = tDate;
            }
        }

        const result = await PostbackLog.deleteMany(query);
        return res.json({ success: true, message: `Cleared ${result.deletedCount || 0} outgoing publisher logs.` });
    } catch (err) {
        console.error('❌ Error clearing outgoing logs:', err);
        return res.status(500).json({ success: false, message: 'Internal Server Error' });
    }
});

// S2S Clear All Outgoing Publisher Logs
router.post('/s2s-postbacks/outgoing/clear-all', adminAuth, async (req, res) => {
    try {
        await connectMongo();
        const PostbackLog = require('../admin/models/postbackLogs');
        const result = await PostbackLog.deleteMany({
            $or: [
                { txnId: /^out_/i },
                { 'payload.publisherRef': { $exists: true } }
            ]
        });
        return res.json({ success: true, message: `All ${result.deletedCount || 0} outgoing publisher logs cleared.` });
    } catch (err) {
        console.error('❌ Error clearing all outgoing logs:', err);
        return res.status(500).json({ success: false, message: 'Internal Server Error' });
    }
});

// S2S Live AJAX clicks refresh with advanced filtering
router.get('/s2s-postbacks/clicks/ajax', adminAuth, async (req, res) => {
    try {
        await connectMongo();
        const TrackerClick = require('../admin/models/trackerClick');
        const { publisher, uid, from, to, quick } = req.query;

        const query = {};

        if (publisher && publisher.trim() !== '') {
            query.referCode = { $regex: new RegExp('^' + publisher.trim() + '$', 'i') };
        }

        if (uid && uid.trim() !== '') {
            const cleanUid = uid.trim();
            query.$or = [
                { publisherUid: { $regex: new RegExp(cleanUid, 'i') } },
                { attributedUserId: { $regex: new RegExp(cleanUid, 'i') } },
                { gaid: { $regex: new RegExp(cleanUid, 'i') } }
            ];
        }

        const { todayStart, todayEnd, yesterdayStart, yesterdayEnd, last7Start } = getIstBounds();

        if (quick === 'today') {
            query.createdAt = { $gte: todayStart, $lte: todayEnd };
        } else if (quick === 'yesterday') {
            query.createdAt = { $gte: yesterdayStart, $lte: yesterdayEnd };
        } else if (quick === 'last7') {
            query.createdAt = { $gte: last7Start };
        } else if (from || to) {
            query.createdAt = {};
            if (from) {
                const fDate = new Date(from);
                fDate.setHours(0, 0, 0, 0);
                query.createdAt.$gte = fDate;
            }
            if (to) {
                const tDate = new Date(to);
                tDate.setHours(23, 59, 59, 999);
                query.createdAt.$lte = tDate;
            }
        }

        const clicks = await TrackerClick.find(query).sort({ createdAt: -1 }).limit(300).lean();
        return res.json({ success: true, count: clicks.length, trackerClicks: clicks || [] });
    } catch (err) {
        console.error('❌ Error fetching tracker clicks ajax:', err);
        return res.status(500).json({ success: false, message: 'Internal Server Error' });
    }
});

// S2S Clear Click Logs by Selected Range / Filter
router.post('/s2s-postbacks/clicks/clear-range', adminAuth, async (req, res) => {
    try {
        await connectMongo();
        const TrackerClick = require('../admin/models/trackerClick');
        const { from, to, publisher } = req.body;

        const query = {};
        if (publisher && publisher.trim() !== '') {
            query.referCode = publisher.trim();
        }

        if (from || to) {
            query.createdAt = {};
            if (from) {
                const fDate = new Date(from);
                fDate.setHours(0, 0, 0, 0);
                query.createdAt.$gte = fDate;
            }
            if (to) {
                const tDate = new Date(to);
                tDate.setHours(23, 59, 59, 999);
                query.createdAt.$lte = tDate;
            }
        }

        const result = await TrackerClick.deleteMany(query);
        return res.json({ success: true, message: `Cleared ${result.deletedCount || 0} click logs.` });
    } catch (err) {
        console.error('❌ Error clearing range clicks:', err);
        return res.status(500).json({ success: false, message: 'Internal Server Error' });
    }
});

// S2S Clear All Click History
router.post('/s2s-postbacks/clicks/clear-all', adminAuth, async (req, res) => {
    try {
        await connectMongo();
        const TrackerClick = require('../admin/models/trackerClick');
        await TrackerClick.deleteMany({});
        return res.json({ success: true, message: 'All campaign click logs cleared successfully.' });
    } catch (err) {
        console.error('❌ Error clearing all clicks:', err);
        return res.status(500).json({ success: false, message: 'Internal Server Error' });
    }
});

// Outgoing Publisher Callback (Case 2) APIs
router.post('/s2s-postbacks/publisher/add', adminAuth, async (req, res) => {
    try {
        await connectMongo();
        const PublisherPostback = require('../admin/models/publisherPostback');
        const { id, referCode, postbackUrl, secretKey, assignedTasks, packageId } = req.body;

        if (!referCode || !postbackUrl || !secretKey) {
            return res.status(400).json({ success: false, message: 'Missing parameters' });
        }

        const tasks = Array.isArray(assignedTasks) ? assignedTasks : (assignedTasks ? [assignedTasks] : []);

        if (id) {
            await PublisherPostback.findByIdAndUpdate(id, {
                referCode: referCode.trim(),
                postbackUrl: postbackUrl.trim(),
                secretKey: secretKey.trim(),
                packageId: packageId ? packageId.trim() : '',
                assignedTasks: tasks,
                isActive: true
            });
        } else {
            await PublisherPostback.findOneAndUpdate(
                { referCode: referCode.trim() },
                {
                    referCode: referCode.trim(),
                    postbackUrl: postbackUrl.trim(),
                    secretKey: secretKey.trim(),
                    packageId: packageId ? packageId.trim() : '',
                    assignedTasks: tasks,
                    isActive: true
                },
                { upsert: true, new: true }
            );
        }

        return res.json({ success: true, message: 'Publisher Callback saved successfully' });
    } catch (err) {
        console.error('❌ Error saving Publisher Postback:', err);
        return res.status(500).json({ success: false, message: 'Internal Server Error' });
    }
});

router.post('/s2s-postbacks/publisher/delete/:id', adminAuth, async (req, res) => {
    try {
        await connectMongo();
        const PublisherPostback = require('../admin/models/publisherPostback');
        await PublisherPostback.findByIdAndDelete(req.params.id);
        return res.json({ success: true, message: 'Publisher Callback deleted successfully' });
    } catch (err) {
        console.error('❌ Error deleting Publisher Postback:', err);
        return res.status(500).json({ success: false, message: 'Internal Server Error' });
    }
});

// Outgoing Publisher Callback (Case 2) Test Execution API
router.post('/s2s-postbacks/publisher/test', adminAuth, async (req, res) => {
    try {
        await connectMongo();
        const PublisherPostback = require('../admin/models/publisherPostback');
        const axios = require('axios');
        const crypto = require('crypto');
        const { id, userId, offerId, coins } = req.body;

        if (!id || !userId || !offerId) {
            return res.status(400).json({ success: false, message: 'Missing test parameters' });
        }

        const publisher = await PublisherPostback.findById(id);
        if (!publisher) {
            return res.status(404).json({ success: false, message: 'Publisher configuration not found' });
        }

        const testCoins = Number(coins || 100);
        const subEventId = '';
        const userPubUid = userId.trim();

        let targetUrl = publisher.postbackUrl.trim();
        let resolvedUrl = targetUrl
            .replace(/\{USER_ID\}/gi, encodeURIComponent(userPubUid))
            .replace(/\{user_id\}/gi, encodeURIComponent(userPubUid))
            .replace(/\{offer_id\}/gi, encodeURIComponent(offerId))
            .replace(/\{coins\}/gi, encodeURIComponent(testCoins))
            .replace(/\{payout\}/gi, encodeURIComponent(testCoins))
            .replace(/\{eventId\}/gi, encodeURIComponent(subEventId))
            .replace(/\{event_id\}/gi, encodeURIComponent(subEventId))
            .replace(/\{gaid\}/gi, '')
            .replace(/\{refer_code\}/gi, encodeURIComponent(publisher.referCode))
            .replace(/\{tracker_code\}/gi, encodeURIComponent(publisher.referCode));

        const isIncomingPromo = resolvedUrl.includes('/incoming-promo') || resolvedUrl.includes('tracker_code=');

        let signature = '';
        if (isIncomingPromo) {
            let extractedEvent = '';
            const match = resolvedUrl.match(/[?&]event=([^&#]+)/i);
            if (match && match[1]) {
                extractedEvent = decodeURIComponent(match[1]);
            } else {
                extractedEvent = subEventId || offerId || '';
            }
            const rawString = `${publisher.secretKey}:${userPubUid}:${extractedEvent}`;
            signature = crypto.createHash('sha256').update(rawString).digest('hex');
        } else {
            const rawString = `${publisher.secretKey}:${userPubUid}:${offerId}:${testCoins}:${subEventId}`;
            signature = crypto.createHash('sha256').update(rawString).digest('hex');
        }

        if (/\{sig\}|\{SHA256_SIG\}/i.test(resolvedUrl)) {
            resolvedUrl = resolvedUrl
                .replace(/\{sig\}/gi, signature)
                .replace(/\{SHA256_SIG\}/gi, signature);
        } else if (!resolvedUrl.includes('sig=')) {
            const connector = resolvedUrl.includes('?') ? '&' : '?';
            if (isIncomingPromo) {
                resolvedUrl = `${resolvedUrl}${connector}sig=${signature}`;
            } else {
                resolvedUrl = `${resolvedUrl}${connector}user_id=${encodeURIComponent(userPubUid)}&offer_id=${encodeURIComponent(offerId)}&coins=${testCoins}&eventId=${subEventId}&sig=${signature}&refer_code=${encodeURIComponent(publisher.referCode)}`;
            }
        }

        const finalUrl = resolvedUrl;

        console.log(`📡 Triggering test S2S postback: ${finalUrl}`);

        let responseStatus = 0;
        let responseData = '';
        try {
            const apiRes = await axios.get(finalUrl, { timeout: 8000 });
            responseStatus = apiRes.status;
            responseData = typeof apiRes.data === 'object' ? JSON.stringify(apiRes.data) : String(apiRes.data);
        } catch (apiErr) {
            responseStatus = apiErr.response ? apiErr.response.status : 500;
            responseData = apiErr.response && apiErr.response.data
                ? (typeof apiErr.response.data === 'object' ? JSON.stringify(apiErr.response.data) : String(apiErr.response.data))
                : apiErr.message;
        }

        return res.json({
            success: true,
            url: finalUrl,
            status: responseStatus,
            response: responseData
        });
    } catch (err) {
        console.error('❌ Error executing publisher S2S test:', err);
        return res.status(500).json({ success: false, message: 'Internal Server Error: ' + err.message });
    }
});

// Incoming Promo Callback (Case 1) APIs
router.post('/s2s-postbacks/promo/add', adminAuth, async (req, res) => {
    try {
        await connectMongo();
        const IncomingPromo = require('../admin/models/incomingPromo');
        const { id, trackerCode, secretKey, offerId, eventId, coins, packageId, oldEventId } = req.body;

        if (!trackerCode || !secretKey || !eventId || !coins) {
            return res.status(400).json({ success: false, message: 'Missing parameters' });
        }

        let promo = null;
        if (id) {
            promo = await IncomingPromo.findById(id);
        }
        if (!promo) {
            promo = await IncomingPromo.findOne({ trackerCode: trackerCode.trim() });
        }
        const newEvent = { eventId: eventId.trim(), coins: Number(coins) };

        if (promo) {
            const evToFilter = (oldEventId || eventId).trim();
            promo.events = (promo.events || []).filter(e => e.eventId !== evToFilter && e.eventId !== eventId.trim());
            promo.events.push(newEvent);
            promo.trackerCode = trackerCode.trim();
            promo.secretKey = secretKey.trim();
            if (offerId) promo.offerId = offerId.trim();
            if (packageId !== undefined) promo.packageId = packageId.trim();
            await promo.save();
        } else {
            await IncomingPromo.create({
                trackerCode: trackerCode.trim(),
                secretKey: secretKey.trim(),
                offerId: offerId ? offerId.trim() : '',
                packageId: packageId ? packageId.trim() : '',
                events: [newEvent],
                isActive: true
            });
        }

        return res.json({ success: true, message: 'Incoming Promo Callback saved successfully' });
    } catch (err) {
        console.error('❌ Error saving Incoming Promo:', err);
        return res.status(500).json({ success: false, message: 'Internal Server Error' });
    }
});

router.post('/s2s-postbacks/promo/delete/:id', adminAuth, async (req, res) => {
    try {
        await connectMongo();
        const IncomingPromo = require('../admin/models/incomingPromo');
        await IncomingPromo.findByIdAndDelete(req.params.id);
        return res.json({ success: true, message: 'Incoming Promo deleted successfully' });
    } catch (err) {
        console.error('❌ Error deleting Incoming Promo:', err);
        return res.status(500).json({ success: false, message: 'Internal Server Error' });
    }
});

// SUPER OFFER PAGE
router.get('/super-offer', adminAuth, checkPermission('superOffer', 'superOfferConfig', 'superOfferProofs', 'superOfferCompleted', 'superOfferHistory', 'dailyTasks', 'appConfig'), async (req, res) => {
    try {
        await connectMongo();
        const appDataDoc = await AppData.findOne({ key: 'appData' }).lean();
        const superOfferConfig = appDataDoc?.config?.superOfferConfig || {};

        const pendingCount = await ScreenshotProof.countDocuments({
            status: 'pending',
            $or: [
                { offerId: { $regex: '^super_offer_', $options: 'i' } },
                { eventName: 'Super Offer Screenshot' },
                { offerName: { $regex: 'Super Offer', $options: 'i' } }
            ]
        });

        const isSuper = req.admin.role === 'superadmin';
        const perms = req.admin.permissions || {};
        const canConfig = isSuper || Boolean(perms.superOffer || perms.superOfferConfig);
        const canProofs = isSuper || Boolean(perms.superOffer || perms.superOfferProofs);
        const canCompleted = isSuper || Boolean(perms.superOffer || perms.superOfferCompleted);
        const canHistory = isSuper || Boolean(perms.superOffer || perms.superOfferHistory);

        res.render('super-offer/manage', {
            config: superOfferConfig,
            pendingCount: pendingCount || 0,
            activePage: 'super-offer',
            photo: req.admin && req.admin.username ? req.admin.username.charAt(0).toUpperCase() : 'A',
            admin: req.admin,
            canConfig,
            canProofs,
            canCompleted,
            canHistory
        });
    } catch (err) {
        console.error('❌ Error rendering Super Offer Page:', err);
        res.status(500).send('Internal Server Error');
    }
});

function sanitizeSoRejectionReason(reason) {
    if (!reason) return '';
    let r = String(reason).trim();
    if (/not clear|app launch|launch proof/i.test(r)) {
        return 'Invalid screenshot. Please re-upload a valid screenshot.';
    }
    return r;
}

// GET SUPER OFFER GLOBAL HISTORY & ANALYTICS
router.get('/admin/super-offer/global-history', adminAuth, async (req, res) => {
    try {
        await connectMongo();
        const search = String(req.query.search || '').trim();
        const status = String(req.query.status || 'all').trim().toLowerCase();
        const methodFilter = String(req.query.method || 'all').trim();
        const fromDateStr = req.query.fromDate ? String(req.query.fromDate).trim() : '';
        const toDateStr = req.query.toDate ? String(req.query.toDate).trim() : '';
        const page = Math.max(1, parseInt(req.query.page) || 1);
        const limit = Math.max(1, Math.min(100, parseInt(req.query.limit) || 25));

        const appDataDoc = (await AppData.findOne({ key: 'appData' }).lean()) || (await AppData.findOne().lean());
        const superOfferConfig = (appDataDoc && appDataDoc.config && appDataDoc.config.superOfferConfig)
            ? appDataDoc.config.superOfferConfig
            : (appDataDoc && appDataDoc.superOfferConfig ? appDataDoc.superOfferConfig : {});

        // Fetch all SuperOfferHistory records
        const allHistories = await SuperOfferHistory.find({}).sort({ createdAt: -1 }).lean();
        const allProofs = await ScreenshotProof.find({
            $or: [
                { offerId: { $regex: '^super_offer_', $options: 'i' } },
                { eventName: 'Super Offer Screenshot' },
                { offerName: { $regex: 'Super Offer', $options: 'i' } }
            ]
        }).sort({ createdAt: -1 }).lean();

        const allRewardDeductions = await RewardHistory.find({
            provider: { $in: ['Mega Offer Rejected', 'Mega offer invalid deduction', 'Super offer invalid deduction', 'Super Offer Rejected'] }
        }).sort({ createdAt: -1 }).lean();

        // Collect all distinct user IDs
        const distinctUserIds = new Set();
        allHistories.forEach(h => { if (h.userId) distinctUserIds.add(String(h.userId).trim()); });
        allProofs.forEach(p => { if (p.userId) distinctUserIds.add(String(p.userId).trim()); });
        allRewardDeductions.forEach(r => { if (r.userId) distinctUserIds.add(String(r.userId).trim()); });

        // Batch load users for efficiency
        const userDocs = await User.find({
            $or: [
                { userId: { $in: Array.from(distinctUserIds) } },
                { email: { $in: Array.from(distinctUserIds) } },
                { gmail: { $in: Array.from(distinctUserIds) } }
            ]
        }).select('userId email gmail name photo coins totalCoins countryCode country').lean();

        const userMap = new Map();
        userDocs.forEach(u => {
            if (u.userId) userMap.set(String(u.userId).trim(), u);
            if (u.email) userMap.set(String(u.email).trim().toLowerCase(), u);
            if (u.gmail) userMap.set(String(u.gmail).trim().toLowerCase(), u);
        });

        // Group by user & package: key = `${userId}_${packageName}`
        const offerMap = new Map();

        // 1. Process SuperOfferHistory
        for (const h of allHistories) {
            const uid = String(h.userId || '').trim();
            const pkg = String(h.packageName || h.appName || 'super_offer_app').trim();
            if (!uid || !pkg) continue;

            const key = `${uid}_${pkg}`;
            if (!offerMap.has(key)) {
                const uDoc = userMap.get(uid) || userMap.get(String(h.userEmail || '').trim().toLowerCase()) || null;
                offerMap.set(key, {
                    key,
                    userId: uid,
                    userName: uDoc?.name || 'User',
                    userEmail: uDoc?.email || uDoc?.gmail || h.userEmail || '',
                    userPhoto: uDoc?.photo || '',
                    currentUserCoins: uDoc?.coins ?? 0,
                    countryCode: uDoc?.countryCode || uDoc?.country || 'IN',
                    packageName: pkg,
                    appName: h.appName || pkg,
                    superOfferId: h.superOfferId || '',
                    activeMethod: Number(h.activeMethod || (h.configSnapshot && h.configSnapshot.activeMethod) || 0),
                    isVerificationEnabled: false,
                    configSnapshot: h.configSnapshot || null,
                    status: 'in_progress',
                    isDeducted: false,
                    deductedCoins: 0,
                    earnedCoins: 0,
                    totalPotentialCoins: 0,
                    startedAt: h.installedAt || h.createdAt || new Date(),
                    lastActivityAt: h.completedAt || h.createdAt || new Date(),
                    steps: {
                        install: { stepName: 'Install App', status: 'not_done', coins: 0, completedAt: null },
                        screenshot: { stepName: 'Screenshot Proof', status: 'not_submitted', coins: 0, imageUrl: '', rejectionReason: '', completedAt: null },
                        usageSteps: []
                    },
                    histories: [],
                    proofs: []
                });
            }

            const item = offerMap.get(key);
            item.histories.push(h);

            if (!item.superOfferId && h.superOfferId) {
                item.superOfferId = h.superOfferId;
            }

            if (h.appName && h.appName !== pkg && item.appName === pkg) {
                item.appName = h.appName;
            }

            const hMethod = Number(h.activeMethod || (h.configSnapshot && h.configSnapshot.activeMethod) || 0);
            if (hMethod > 0 && (!item.activeMethod || item.activeMethod < hMethod)) {
                item.activeMethod = hMethod;
            }

            const hTime = h.completedAt || h.createdAt;
            if (hTime && new Date(hTime) > new Date(item.lastActivityAt)) {
                item.lastActivityAt = hTime;
            }
            const hStart = h.installedAt || h.createdAt;
            if (hStart && new Date(hStart) < new Date(item.startedAt)) {
                item.startedAt = hStart;
            }

            if (h.stepType === 'install' || h.stepType === 'ad' || (h.stepNumber === 1 && h.stepType !== 'usage' && h.stepType !== 'daily_usage' && h.stepType !== 'screenshot')) {
                if (item.steps.install.status !== 'completed' || !item.steps.install.coins) {
                    item.steps.install.status = (h.status === 'completed' || h.status === 'approved' || Number(h.coins) > 0) ? 'completed' : (h.status || 'in_progress');
                    item.steps.install.coins = Number(h.coins) > 0 ? Number(h.coins) : (Number(h.configSnapshot?.reward) || (item.activeMethod === 1 ? 2 : 900));
                    item.steps.install.completedAt = h.completedAt || h.createdAt;
                    if (h.stepType === 'ad' || h.name === 'Watch Ad' || h.stepName === 'Watch Ad' || item.activeMethod === 1) {
                        item.steps.install.stepName = 'Watch Ad';
                    }
                }
            } else if (h.stepType === 'screenshot') {
                if (h.status === 'rejected') {
                    item.steps.screenshot.rejectedCount = (item.steps.screenshot.rejectedCount || 0) + 1;
                }
                if (h.status === 'approved' || h.status === 'completed') {
                    item.steps.screenshot.status = 'approved';
                    item.steps.screenshot.coins = Number(h.coins) || 700;
                    item.steps.screenshot.submittedAt = h.createdAt;
                    item.steps.screenshot.completedAt = h.completedAt || h.createdAt;
                    item.steps.screenshot.reviewedAt = h.completedAt || h.createdAt;
                    if (h.proofImageUrl) item.steps.screenshot.imageUrl = h.proofImageUrl;
                } else if (item.steps.screenshot.status !== 'approved') {
                    item.steps.screenshot.status = h.status;
                    if (Number(h.coins) > 0) item.steps.screenshot.coins = Number(h.coins);
                    item.steps.screenshot.submittedAt = h.createdAt;
                    item.steps.screenshot.rejectionReason = h.rejectionReason || '';
                    if (h.proofImageUrl) item.steps.screenshot.imageUrl = h.proofImageUrl;
                }
            } else if (h.stepType === 'deduction' || h.status === 'deducted') {
                const isCurrentSession = !item.superOfferId || !h.superOfferId || h.superOfferId === item.superOfferId;
                const isAfterInstall = !item.steps.install.completedAt || new Date(h.createdAt) >= new Date(item.steps.install.completedAt);
                if (isCurrentSession && isAfterInstall) {
                    item.isDeducted = true;
                    item.deductedCoins = Math.max(item.deductedCoins || 0, Math.abs(Number(h.coins) || 0));
                }
            }
        }

        // 2. Process ScreenshotProof
        for (const p of allProofs) {
            const uid = String(p.userId || '').trim();
            const pkg = (p.packageName || (p.offerId && p.offerId.startsWith('super_offer_') ? p.offerId.replace('super_offer_', '') : '') || p.appName || '').trim();
            if (!uid || !pkg || pkg === 'super_offer_app') continue;

            const key = `${uid}_${pkg}`;
            if (!offerMap.has(key)) {
                const uDoc = userMap.get(uid) || userMap.get(String(p.userEmail || '').trim().toLowerCase()) || null;
                offerMap.set(key, {
                    key,
                    userId: uid,
                    userName: uDoc?.name || 'User',
                    userEmail: uDoc?.email || uDoc?.gmail || p.userEmail || '',
                    userPhoto: uDoc?.photo || '',
                    currentUserCoins: uDoc?.coins ?? 0,
                    countryCode: uDoc?.countryCode || uDoc?.country || 'IN',
                    packageName: pkg,
                    appName: p.appName || pkg,
                    superOfferId: p.superOfferId || '',
                    activeMethod: 4,
                    isVerificationEnabled: true,
                    configSnapshot: p.configSnapshot || null,
                    status: 'in_progress',
                    isDeducted: false,
                    deductedCoins: 0,
                    earnedCoins: 0,
                    totalPotentialCoins: 0,
                    startedAt: p.createdAt || new Date(),
                    lastActivityAt: p.createdAt || new Date(),
                    steps: {
                        install: { stepName: 'Install App', status: 'completed', coins: 0, completedAt: p.createdAt },
                        screenshot: { stepName: 'Screenshot Proof', status: 'not_submitted', coins: 0, imageUrl: '', rejectionReason: '', createdAt: null, submittedAt: null, completedAt: null, reviewedAt: null, rejectedCount: 0 },
                        usageSteps: []
                    },
                    histories: [],
                    proofs: []
                });
            }

            const item = offerMap.get(key);
            item.proofs.push(p);

            if (!item.superOfferId && p.superOfferId) {
                item.superOfferId = p.superOfferId;
            }

            // A submitted screenshot proof inherently confirms app installation!
            if (item.steps.install.status !== 'completed') {
                item.steps.install.status = 'completed';
                if (!item.steps.install.completedAt) {
                    item.steps.install.completedAt = p.createdAt || item.startedAt;
                }
            }

            let imgUrl = p.imageUrl || p.proofImageUrl || '';
            if (imgUrl && !imgUrl.startsWith('http') && !imgUrl.startsWith('/') && !imgUrl.startsWith('data:')) {
                imgUrl = '/' + imgUrl;
            }

            if (p.status === 'rejected') {
                item.steps.screenshot.rejectedCount = (item.steps.screenshot.rejectedCount || 0) + 1;
            }

            if (p.status === 'pending') {
                item.steps.screenshot.status = 'pending';
                if (Number(p.coins) > 0) item.steps.screenshot.coins = Number(p.coins);
                item.steps.screenshot.submittedAt = p.createdAt;
                item.steps.screenshot.completedAt = null;
                item.steps.screenshot.reviewedAt = null;
                item.steps.screenshot.rejectionReason = '';
                item.steps.screenshot.imageUrl = imgUrl || item.steps.screenshot.imageUrl;
                item.steps.screenshot._hasPendingSet = true;
            } else if (p.status === 'approved' || p.status === 'completed') {
                if (!item.steps.screenshot._hasPendingSet) {
                    item.steps.screenshot.status = 'approved';
                    item.steps.screenshot.coins = Number(p.coins) || item.steps.screenshot.coins || 700;
                    item.steps.screenshot.submittedAt = p.createdAt;
                    item.steps.screenshot.completedAt = p.reviewedAt || p.createdAt;
                    item.steps.screenshot.reviewedAt = p.reviewedAt || p.createdAt;
                    item.steps.screenshot.imageUrl = imgUrl || item.steps.screenshot.imageUrl;
                }
            } else if (item.steps.screenshot.status !== 'approved' && !item.steps.screenshot._hasPendingSet) {
                item.steps.screenshot.status = p.status;
                if (Number(p.coins) > 0) item.steps.screenshot.coins = Number(p.coins);
                item.steps.screenshot.submittedAt = p.createdAt;
                item.steps.screenshot.rejectionReason = p.rejectionReason || '';
                item.steps.screenshot.imageUrl = imgUrl || item.steps.screenshot.imageUrl;
            }
        }

        // 3. Process RewardHistory Deductions
        for (const r of allRewardDeductions) {
            const uid = String(r.userId || '').trim();
            if (!uid) continue;
            const rPkg = String(r.packageName || r.appName || '').trim();
            if (!rPkg || rPkg === 'Mega Offer' || rPkg === 'Super Offer' || rPkg === 'opdiamond') continue;

            for (const item of offerMap.values()) {
                if ((item.userId === uid || item.userEmail === uid) && (rPkg === item.packageName || rPkg === item.appName)) {
                    const rSoId = String(r.superOfferId || r.offerId || '').trim();
                    const isCurrentSession = !item.superOfferId || !rSoId || rSoId === item.superOfferId;
                    const isAfterInstall = !item.steps.install.completedAt || new Date(r.createdAt) >= new Date(item.steps.install.completedAt);
                    if (isCurrentSession && isAfterInstall) {
                        item.isDeducted = true;
                        item.deductedCoins = Math.max(item.deductedCoins || 0, Math.abs(Number(r.coins) || 0));
                    }
                }
            }
        }

        // 4. Finalize Status, Steps, Coins calculation for each offer
        const allOffers = [];
        let totalCoinsDistributed = 0;
        let totalCoinsDeducted = 0;
        let totalCompletedCount = 0;
        let totalInProgressCount = 0;
        let totalPendingProofCount = 0;
        let totalRemovedCount = 0;
        let totalUninstalledCount = 0;

        for (const item of offerMap.values()) {
            if (!item.activeMethod || item.activeMethod === 0) {
                if (item.proofs.length > 0 || item.steps.screenshot.status !== 'not_submitted') {
                    item.activeMethod = 4;
                } else if (item.histories.some(h => h.stepType === 'usage' || h.stepType === 'daily_usage')) {
                    item.activeMethod = 3;
                } else {
                    item.activeMethod = Number(superOfferConfig.activeMethod || 1);
                }
            }

            const snapshot = item.configSnapshot || superOfferConfig;
            const configuredUsageSteps = (item.activeMethod === 4)
                ? ((Array.isArray(snapshot.usageStepsM4) && snapshot.usageStepsM4.length > 0) ? snapshot.usageStepsM4 : (Array.isArray(snapshot.usageSteps) ? snapshot.usageSteps : (superOfferConfig.usageStepsM4 || superOfferConfig.usageSteps || [])))
                : ((Array.isArray(snapshot.usageStepsM3) && snapshot.usageStepsM3.length > 0) ? snapshot.usageStepsM3 : (Array.isArray(snapshot.usageSteps) ? snapshot.usageSteps : (superOfferConfig.usageStepsM3 || superOfferConfig.usageSteps || [])));

            let usageCoinsTotal = 0;
            let earnedUsage = 0;
            let allUsageDone = true;

            const usageHistories = item.histories.filter(h => h.stepType === 'usage' || h.stepType === 'daily_usage');

            if (item.activeMethod >= 3 && configuredUsageSteps.length > 0) {
                item.steps.usageSteps = configuredUsageSteps.map((st, idx) => {
                    const expectedStepNum = Number(st.stepNumber) || (idx + 1);
                    const userHistory = usageHistories.find(h => {
                        if (h.stepName && st.name && h.stepName.trim().toLowerCase() === st.name.trim().toLowerCase()) return true;
                        if (h.stepNumber === expectedStepNum || h.stepNumber === (idx + 1)) return true;
                        return false;
                    });

                    const isDone = Boolean(st.completed === true || st.isCompleted === true) || (userHistory && (userHistory.status === 'completed' || userHistory.status === 'approved'));
                    const isSkipped = st.status === 'skipped' || (userHistory && userHistory.status === 'skipped');
                    const stepStatus = isDone ? 'completed' : (isSkipped ? 'skipped' : 'pending');

                    if (!isDone && !isSkipped) allUsageDone = false;

                    const stepCoins = Number(st.coins) || 0;
                    usageCoinsTotal += stepCoins;
                    if (isDone) earnedUsage += stepCoins;

                    return {
                        stepNumber: expectedStepNum,
                        name: st.name || `Use App Step ${idx + 1}`,
                        coins: stepCoins,
                        usageMinutes: Number(st.minutes) || (Number(st.usageSeconds) ? Math.ceil(Number(st.usageSeconds) / 60) : 5),
                        usageSeconds: Number(st.usageSeconds) || ((Number(st.minutes) || 5) * 60),
                        status: stepStatus,
                        completedAt: userHistory?.completedAt || userHistory?.createdAt || null
                    };
                });
            }

            const isInstallDone = item.steps.install.status === 'completed';
            const defaultInstallReward = Number(snapshot.reward) || Number(superOfferConfig.reward) || 850;
            const installReward = (Number(item.steps.install.coins) > 0) ? Number(item.steps.install.coins) : defaultInstallReward;
            item.steps.install.coins = installReward;
            const earnedInstall = isInstallDone ? installReward : 0;

            const isScreenshotApproved = item.steps.screenshot.status === 'approved';
            const screenshotReward = Number(item.steps.screenshot.coins) || Number(snapshot.screenshotCoins) || Number(superOfferConfig.screenshotCoins) || 700;
            item.steps.screenshot.coins = screenshotReward;
            const earnedScreenshot = isScreenshotApproved ? screenshotReward : 0;

            if (item.activeMethod === 4) {
                item.totalPotentialCoins = installReward + screenshotReward + usageCoinsTotal;
                item.earnedCoins = earnedInstall + earnedScreenshot + earnedUsage;
            } else if (item.activeMethod === 3) {
                item.totalPotentialCoins = installReward + usageCoinsTotal;
                item.earnedCoins = earnedInstall + earnedUsage;
            } else {
                item.totalPotentialCoins = installReward;
                item.earnedCoins = earnedInstall;
            }

            const currentHistories = item.superOfferId
                ? item.histories.filter(h => !h.superOfferId || h.superOfferId === item.superOfferId)
                : item.histories;
            const currentProofs = item.superOfferId
                ? item.proofs.filter(p => !p.superOfferId || p.superOfferId === item.superOfferId)
                : item.proofs;

            const installTime = item.steps.install.completedAt || item.startedAt;

            const hasUninstalled = currentHistories.some(h =>
                (h.status === 'uninstalled' || h.stepType === 'uninstalled') && (!installTime || new Date(h.createdAt) >= new Date(installTime))
            ) || currentProofs.some(p => p.status === 'uninstalled' && (!installTime || new Date(p.createdAt) >= new Date(installTime)));

            const hasRemoved = currentHistories.some(h =>
                (h.status === 'removed' || h.stepType === 'removed') && (!installTime || new Date(h.createdAt) >= new Date(installTime))
            ) || currentProofs.some(p => p.status === 'removed' && (!installTime || new Date(p.createdAt) >= new Date(installTime)));

            item.hasRemoved = hasRemoved;
            item.hasUninstalled = hasUninstalled;

            if (item.isDeducted) {
                item.overallStatus = 'deducted';
                totalCoinsDeducted += (item.deductedCoins || 0);
            } else if (hasUninstalled) {
                item.overallStatus = 'uninstalled';
                totalUninstalledCount++;
            } else if (hasRemoved) {
                item.overallStatus = 'removed';
                totalRemovedCount++;
            } else if (item.activeMethod === 4) {
                if (isInstallDone && isScreenshotApproved && allUsageDone) {
                    item.overallStatus = 'completed';
                    totalCompletedCount++;
                } else if (item.steps.screenshot.status === 'pending' || item.steps.screenshot.status === 'pending_proof') {
                    item.overallStatus = 'pending_proof';
                    totalPendingProofCount++;
                } else {
                    item.overallStatus = 'in_progress';
                    totalInProgressCount++;
                }
            } else if (item.activeMethod === 3) {
                if (isInstallDone && allUsageDone) {
                    item.overallStatus = 'completed';
                    totalCompletedCount++;
                } else {
                    item.overallStatus = 'in_progress';
                    totalInProgressCount++;
                }
            } else {
                if (isInstallDone) {
                    item.overallStatus = 'completed';
                    totalCompletedCount++;
                } else {
                    item.overallStatus = 'in_progress';
                    totalInProgressCount++;
                }
            }

            if (item.isDeducted) {
                totalCoinsDeducted += (item.deductedCoins || 0);
            }

            totalCoinsDistributed += item.earnedCoins;
            allOffers.push(item);
        }

        // Calculate Today & Yesterday installs in Indian Standard Time (IST / UTC+5:30)
        const nowUtc = new Date();
        const istOffsetMs = 5.5 * 60 * 60 * 1000;
        const nowIst = new Date(nowUtc.getTime() + istOffsetMs);

        const todayDateStr = nowIst.toISOString().split('T')[0];
        const todayStartUtc = new Date(`${todayDateStr}T00:00:00+05:30`);
        const todayEndUtc = new Date(`${todayDateStr}T23:59:59.999+05:30`);

        const yesterdayIst = new Date(nowIst.getTime() - 24 * 60 * 60 * 1000);
        const yesterdayDateStr = yesterdayIst.toISOString().split('T')[0];
        const yesterdayStartUtc = new Date(`${yesterdayDateStr}T00:00:00+05:30`);
        const yesterdayEndUtc = new Date(`${yesterdayDateStr}T23:59:59.999+05:30`);

        let todayInstallsCount = 0;
        let yesterdayInstallsCount = 0;
        let todayCompletedCount = 0;

        for (const item of allOffers) {
            const sTime = item.startedAt ? new Date(item.startedAt) : null;
            if (sTime) {
                if (sTime >= todayStartUtc && sTime <= todayEndUtc) {
                    todayInstallsCount++;
                } else if (sTime >= yesterdayStartUtc && sTime <= yesterdayEndUtc) {
                    yesterdayInstallsCount++;
                }
            }
            if (item.overallStatus === 'completed' && item.lastActivityAt) {
                const aTime = new Date(item.lastActivityAt);
                if (aTime >= todayStartUtc && aTime <= todayEndUtc) {
                    todayCompletedCount++;
                }
            }
        }

        const stats = {
            totalStarted: allOffers.length,
            todayInstalls: todayInstallsCount,
            yesterdayInstalls: yesterdayInstallsCount,
            totalCompleted: totalCompletedCount,
            todayCompleted: todayCompletedCount,
            totalInProgress: totalInProgressCount,
            totalPendingProof: totalPendingProofCount,
            totalRemoved: totalRemovedCount,
            totalUninstalled: totalUninstalledCount,
            totalCoinsDistributed,
            totalCoinsDeducted
        };

        let filtered = allOffers;

        if (status && status !== 'all') {
            if (status === 'removed') {
                filtered = filtered.filter(o => o.overallStatus === 'removed' || o.hasRemoved === true || o.status === 'removed' || o.isDeducted === true);
            } else if (status === 'uninstalled') {
                filtered = filtered.filter(o => o.overallStatus === 'uninstalled' || o.hasUninstalled === true || o.status === 'uninstalled');
            } else if (status === 'deducted') {
                filtered = filtered.filter(o => o.isDeducted === true || o.deductedCoins > 0 || o.overallStatus === 'deducted');
            } else if (status === 'completed') {
                filtered = filtered.filter(o => o.overallStatus === 'completed' && !o.hasRemoved && !o.hasUninstalled);
            } else if (status === 'pending_proof') {
                filtered = filtered.filter(o => o.overallStatus === 'pending_proof');
            } else if (status === 'in_progress') {
                filtered = filtered.filter(o => o.overallStatus === 'in_progress' && !o.hasRemoved && !o.hasUninstalled);
            } else {
                filtered = filtered.filter(o => o.overallStatus === status);
            }
        }

        if (methodFilter && methodFilter !== 'all') {
            const mNum = parseInt(methodFilter, 10);
            filtered = filtered.filter(o => o.activeMethod === mNum);
        }

        if (fromDateStr) {
            const fDate = new Date(fromDateStr);
            fDate.setHours(0, 0, 0, 0);
            filtered = filtered.filter(o => (o.startedAt && new Date(o.startedAt) >= fDate) || (o.lastActivityAt && new Date(o.lastActivityAt) >= fDate));
        }

        if (toDateStr) {
            const tDate = new Date(toDateStr);
            tDate.setHours(23, 59, 59, 999);
            filtered = filtered.filter(o => (o.startedAt && new Date(o.startedAt) <= tDate) || (o.lastActivityAt && new Date(o.lastActivityAt) <= tDate));
        }

        if (search) {
            const sLower = search.toLowerCase();
            filtered = filtered.filter(o =>
                (o.userId && o.userId.toLowerCase().includes(sLower)) ||
                (o.userEmail && o.userEmail.toLowerCase().includes(sLower)) ||
                (o.userName && o.userName.toLowerCase().includes(sLower)) ||
                (o.packageName && o.packageName.toLowerCase().includes(sLower)) ||
                (o.appName && o.appName.toLowerCase().includes(sLower))
            );
        }

        filtered.sort((a, b) => new Date(b.lastActivityAt || 0) - new Date(a.lastActivityAt || 0));

        const total = filtered.length;
        const totalPages = Math.ceil(total / limit) || 1;
        const startIndex = (page - 1) * limit;
        const paginatedItems = filtered.slice(startIndex, startIndex + limit);

        return res.json({
            success: true,
            stats,
            items: paginatedItems,
            pagination: {
                total,
                page,
                limit,
                totalPages
            }
        });
    } catch (err) {
        console.error('🔥 Error fetching global super offer history:', err);
        return res.status(500).json({ success: false, message: 'Internal server error', error: err.message });
    }
});

// GET SUPER OFFER PENDING PROOFS
router.get('/admin/super-offer/pending-proofs', adminAuth, async (req, res) => {
    try {
        await connectMongo();
        const search = String(req.query.search || '').trim();
        const status = String(req.query.status || 'pending').trim();
        const sort = String(req.query.sort || 'asc').trim().toLowerCase();
        const sortOrder = sort === 'desc' ? -1 : 1;
        const page = Math.max(1, parseInt(req.query.page) || 1);
        const limit = Math.max(1, parseInt(req.query.limit) || 30);

        const andConditions = [
            {
                $or: [
                    { offerId: { $regex: '^super_offer_', $options: 'i' } },
                    { eventName: 'Super Offer Screenshot' },
                    { offerName: { $regex: 'Super Offer', $options: 'i' } }
                ]
            }
        ];

        if (status && status !== 'all') {
            if (status === 'removed') {
                andConditions.push({
                    $or: [
                        { status: 'removed' },
                        { rejectionReason: { $regex: 'remove', $options: 'i' } },
                        { rejectionReason: { $regex: 'reject', $options: 'i' } }
                    ]
                });
            } else if (status === 'uninstalled') {
                andConditions.push({
                    $or: [
                        { status: 'uninstalled' },
                        { rejectionReason: { $regex: 'uninstall', $options: 'i' } }
                    ]
                });
            } else if (status === 'rejected') {
                andConditions.push({ status: 'rejected' });
            } else if (status === 'completed' || status === 'approved') {
                andConditions.push({
                    $or: [
                        { status: 'approved' },
                        { status: 'completed' }
                    ]
                });
            } else {
                andConditions.push({ status: status });
            }
        }

        if (search) {
            andConditions.push({
                $or: [
                    { userId: { $regex: search, $options: 'i' } },
                    { appName: { $regex: search, $options: 'i' } },
                    { userEmail: { $regex: search, $options: 'i' } },
                    { packageName: { $regex: search, $options: 'i' } }
                ]
            });
        }

        const totalCount = await ScreenshotProof.countDocuments({ $and: andConditions });
        const totalPages = Math.ceil(totalCount / limit) || 1;
        let proofs = await ScreenshotProof.find({ $and: andConditions })
            .sort({ createdAt: sortOrder })
            .skip((page - 1) * limit)
            .limit(limit)
            .lean();

        if (proofs.length > 0) {
            const seenPendingKeys = new Set();
            proofs = proofs.filter(p => {
                if (p.status !== 'pending') return true;
                const pkg = p.packageName || (p.offerId ? p.offerId.replace('super_offer_', '') : '') || '';
                const userKey = String(p.userId || p.userEmail || p._id).trim();
                const key = `${userKey}_${pkg}`;
                if (seenPendingKeys.has(key)) {
                    // Filter duplicate in memory display only; NEVER delete from database on a GET request!
                    return false;
                }
                seenPendingKeys.add(key);
                return true;
            });
        }

        if (proofs.length > 0) {
            const appDataDoc = await AppData.findOne({ key: 'appData' }).lean();
            const superOfferConfig = appDataDoc?.config?.superOfferConfig || {};
            const configuredUsageSteps = Array.isArray(superOfferConfig.usageStepsM4) && superOfferConfig.usageStepsM4.length > 0
                ? superOfferConfig.usageStepsM4
                : (Array.isArray(superOfferConfig.usageSteps) ? superOfferConfig.usageSteps : []);

            const userIds = Array.from(new Set(proofs.map(p => String(p.userId || '').trim()).filter(Boolean)));
            const userEmails = Array.from(new Set(proofs.map(p => String(p.userEmail || '').trim().toLowerCase()).filter(Boolean)));
            const validObjectIds = userIds.filter(id => mongoose.Types.ObjectId.isValid(id)).map(id => new mongoose.Types.ObjectId(id));

            const [histories, userDocs] = await Promise.all([
                SuperOfferHistory.find({
                    userId: { $in: userIds }
                }).lean(),
                User.find({
                    $or: [
                        { userId: { $in: userIds } },
                        ...(validObjectIds.length > 0 ? [{ _id: { $in: validObjectIds } }] : []),
                        ...(userEmails.length > 0 ? [{ email: { $in: userEmails } }, { gmail: { $in: userEmails } }] : [])
                    ]
                }).select('userId email gmail countryCode country').lean()
            ]);

            const userCountryMap = {};
            (userDocs || []).forEach(u => {
                const c = String(u.countryCode || u.country || 'IN').trim().toUpperCase() || 'IN';
                if (u.userId) userCountryMap[String(u.userId).trim()] = c;
                if (u.email) userCountryMap[String(u.email).trim().toLowerCase()] = c;
                if (u.gmail) userCountryMap[String(u.gmail).trim().toLowerCase()] = c;
                if (u._id) userCountryMap[String(u._id).trim()] = c;
            });

            proofs = proofs.map(proof => {
                const pkgName = proof.offerId ? proof.offerId.replace('super_offer_', '') : (proof.packageName || '');
                const userHistories = histories.filter(h => {
                    if (String(h.userId).trim() !== String(proof.userId).trim()) return false;
                    if (proof.superOfferId && h.superOfferId && proof.superOfferId === h.superOfferId) return true;
                    if (pkgName && (h.packageName === pkgName || (h.offerId && h.offerId.includes(pkgName)))) return true;
                    if (proof.appName && h.appName === proof.appName) return true;
                    return false;
                });

                // 1. Install Step: Submitting a screenshot proof inherently confirms app was installed!
                const hasInstallHistory = userHistories.some(h => 
                    (h.stepType === 'install' || h.name === 'Install App' || h.stepName === 'Install App') && 
                    (h.status === 'completed' || h.status === 'approved' || h.status === 'installed')
                );
                const isInstallDone = hasInstallHistory || Boolean(proof.createdAt) || ['pending', 'approved', 'completed'].includes(proof.status);
                const installHist = userHistories.find(h => (h.stepType === 'install' || h.name === 'Install App' || h.stepName === 'Install App'));

                // 2. Resolve offer config snapshot
                const snapshot = proof.configSnapshot || userHistories.find(h => h.configSnapshot)?.configSnapshot || superOfferConfig;
                const proofMethod = Number(proof.activeMethod || snapshot?.activeMethod || 4);
                const defaultInstallReward = Number(snapshot?.reward) || Number(superOfferConfig?.reward) || 850;
                const installReward = Number(installHist?.coins) > 0 ? Number(installHist.coins) : defaultInstallReward;
                const installCompletedAt = installHist?.completedAt || installHist?.createdAt || proof.createdAt || null;

                // 3. Screenshot Step
                const isScreenshotApproved = (proof.status === 'approved' || proof.status === 'completed');
                const screenshotReward = Number(proof.coins) || Number(snapshot?.screenshotCoins) || Number(superOfferConfig?.screenshotCoins) || 700;
                const screenshotCompletedAt = isScreenshotApproved ? (proof.reviewedAt || proof.updatedAt || proof.createdAt) : null;

                // 4. Usage Steps from snapshot / config
                const configuredSteps = (proofMethod === 4)
                    ? ((Array.isArray(snapshot?.usageStepsM4) && snapshot.usageStepsM4.length > 0) ? snapshot.usageStepsM4 : (Array.isArray(snapshot?.usageSteps) && snapshot.usageSteps.length > 0 ? snapshot.usageSteps : (superOfferConfig.usageStepsM4 || superOfferConfig.usageSteps || [])))
                    : ((Array.isArray(snapshot?.usageStepsM3) && snapshot.usageStepsM3.length > 0) ? snapshot.usageStepsM3 : (Array.isArray(snapshot?.usageSteps) && snapshot.usageSteps.length > 0 ? snapshot.usageSteps : (superOfferConfig.usageStepsM3 || superOfferConfig.usageSteps || [])));

                const usageHistories = userHistories.filter(h => h.stepType === 'usage' || h.stepType === 'daily_usage');
                let allUsageDone = true;
                let completedUsageCount = 0;
                let earnedUsageCoins = 0;

                const usageStepsDetail = (configuredSteps || []).map((st, idx) => {
                    const expectedStepNum = Number(st.stepNumber) || (idx + 1);
                    const uHist = usageHistories.find(h => {
                        if (h.stepName && st.name && h.stepName.trim().toLowerCase() === st.name.trim().toLowerCase()) return true;
                        if (h.stepNumber === expectedStepNum || h.stepNumber === (idx + 1)) return true;
                        return false;
                    });
                    const isDone = Boolean(st.completed === true || st.isCompleted === true) || (uHist && (uHist.status === 'completed' || uHist.status === 'approved'));
                    const isSkipped = st.status === 'skipped' || (uHist && uHist.status === 'skipped');
                    const stepCoins = Number(st.coins) || 0;

                    if (isDone) {
                        completedUsageCount++;
                        earnedUsageCoins += stepCoins;
                    } else if (!isSkipped) {
                        allUsageDone = false;
                    }

                    return {
                        stepNumber: expectedStepNum,
                        name: st.name || `Use App Step ${idx + 1}`,
                        coins: stepCoins,
                        usageMinutes: Number(st.minutes) || (Number(st.usageSeconds) ? Math.ceil(Number(st.usageSeconds) / 60) : 5),
                        usageSeconds: Number(st.usageSeconds) || ((Number(st.minutes) || 5) * 60),
                        status: isDone ? 'completed' : (isSkipped ? 'skipped' : 'pending'),
                        completedAt: uHist?.completedAt || uHist?.createdAt || null
                    };
                });

                const totalSteps = 1 + 1 + usageStepsDetail.length;
                const completedSteps = (isInstallDone ? 1 : 0) + (isScreenshotApproved ? 1 : 0) + completedUsageCount;
                const allStepsDone = isInstallDone && isScreenshotApproved && (usageStepsDetail.length === 0 || allUsageDone);

                const earnedCoins = (isInstallDone ? installReward : 0) + (isScreenshotApproved ? screenshotReward : 0) + earnedUsageCoins;
                const totalPotentialCoins = installReward + (proofMethod === 4 ? screenshotReward : 0) + usageStepsDetail.reduce((sum, s) => sum + (s.coins || 0), 0);

                let imgUrl = proof.imageUrl || proof.proofImageUrl || '';
                if (imgUrl && !imgUrl.startsWith('http') && !imgUrl.startsWith('/') && !imgUrl.startsWith('data:')) {
                    imgUrl = '/' + imgUrl;
                }

                const steps = {
                    install: {
                        stepName: 'Install App',
                        status: isInstallDone ? 'completed' : 'pending',
                        coins: installReward,
                        completedAt: installCompletedAt
                    },
                    screenshot: {
                        stepName: 'Screenshot Verification',
                        status: proof.status || 'pending',
                        coins: screenshotReward,
                        imageUrl: imgUrl,
                        rejectionReason: proof.rejectionReason || '',
                        submittedAt: proof.createdAt || null,
                        completedAt: screenshotCompletedAt
                    },
                    usageSteps: usageStepsDetail
                };

                const userCountry = userCountryMap[String(proof.userId || '').trim()] ||
                    (proof.userEmail && userCountryMap[String(proof.userEmail || '').trim().toLowerCase()]) ||
                    proof.countryCode ||
                    'IN';

                // User Install Count: Count how many times this user has installed this app (completed & pending statuses only)
                const proofUids = [proof.userId, String(proof.userId).trim(), ...(proof.userEmail ? [proof.userEmail] : [])].filter(Boolean);
                const validInstallStatuses = ['completed', 'pending', 'approved', 'installed'];
                const matchingInstalls = (histories || []).filter(h => {
                    const uMatch = proofUids.includes(h.userId) || proofUids.includes(String(h.userId).trim()) || (h.userEmail && proofUids.includes(h.userEmail));
                    if (!uMatch) return false;
                    const isThisPkg = (pkgName && (h.packageName === pkgName || (h.offerId && h.offerId.includes(pkgName)))) ||
                                      (proof.appName && h.appName && h.appName.trim().toLowerCase() === proof.appName.trim().toLowerCase());
                    if (!isThisPkg) return false;
                    const isInstallStep = (h.stepType === 'install' || h.name === 'Install App' || h.stepName === 'Install App');
                    if (!isInstallStep) return false;
                    const st = String(h.status || '').toLowerCase().trim();
                    return validInstallStatuses.includes(st);
                });
                const installCount = matchingInstalls.length > 0 ? matchingInstalls.length : 1;

                return {
                    ...proof,
                    countryCode: userCountry,
                    packageName: pkgName,
                    installCount,
                    activeMethod: proofMethod,
                    isInstallDone,
                    isScreenshotApproved,
                    allUsageDone,
                    allStepsCompleted: allStepsDone,
                    completedStepsCount: completedSteps,
                    totalStepsCount: totalSteps,
                    configuredUsageCount: usageStepsDetail.length,
                    completedUsageCount,
                    earnedCoins,
                    totalPotentialCoins,
                    steps
                };
            });

            if (status === 'completed') {
                proofs = proofs.filter(p => p.allStepsCompleted === true);
            }
        }

        const actualPendingCount = await ScreenshotProof.countDocuments({
            $or: [
                { offerId: { $regex: '^super_offer_', $options: 'i' } },
                { eventName: 'Super Offer Screenshot' },
                { offerName: { $regex: 'Super Offer', $options: 'i' } }
            ],
            status: 'pending'
        });

        const approvedScreenshotsCount = await ScreenshotProof.countDocuments({
            status: 'approved',
            imageUrl: { $exists: true, $ne: '' }
        }).catch(() => 0);

        return res.json({
            success: true,
            proofs,
            pendingCount: actualPendingCount,
            approvedScreenshotsCount: approvedScreenshotsCount || 0,
            pagination: {
                page,
                limit,
                total: totalCount,
                totalPages
            }
        });
    } catch (err) {
        console.error('🔥 Error fetching super offer pending proofs:', err);
        return res.status(500).json({ success: false, message: 'Server error' });
    }
});

// APPROVE SUPER OFFER SCREENSHOT PROOF
router.post('/admin/super-offer/approve-proof/:id', adminAuth, async (req, res) => {
    try {
        await connectMongo();
        const proofId = req.params.id;
        let proof = null;
        if (mongoose.Types.ObjectId.isValid(proofId)) {
            proof = await ScreenshotProof.findById(proofId);
        }
        if (!proof) {
            proof = await ScreenshotProof.findOne({
                $or: [
                    { offerId: proofId },
                    { offerId: 'super_offer_' + proofId },
                    { packageName: proofId }
                ]
            }).sort({ createdAt: -1 });
        }
        if (!proof) return res.status(404).json({ success: false, message: 'Proof not found' });

        if (proof.status === 'approved') {
            return res.json({ success: true, message: 'Proof is already approved' });
        }

        let rewardCoins = Number(proof.coins) || 0;
        if (rewardCoins <= 0) {
            const appDataDoc = await AppData.findOne({ key: 'appData' }).lean();
            const superOfferConfig = appDataDoc?.config?.superOfferConfig || {};
            rewardCoins = Number(superOfferConfig.screenshotCoins) || Math.round((Number(superOfferConfig.reward) || 768) * 0.75);
        }

        proof.status = 'approved';
        proof.coins = rewardCoins;
        proof.rejectionReason = '';
        proof.reviewedAt = new Date();
        proof.reviewedBy = req.admin?.username || 'admin';
        await proof.save();

        // Safety: Auto-cleanup duplicate pending proofs ONLY for the EXACT SAME user and offer
        try {
            const pkgName = proof.offerId ? proof.offerId.replace('super_offer_', '') : (proof.packageName || '');
            const targetUserIds = [proof.userId, String(proof.userId).trim(), ...(proof.userEmail ? [proof.userEmail] : [])].filter(Boolean);
            const offerConditions = [
                ...(pkgName ? [{ offerId: 'super_offer_' + pkgName }, { offerId: pkgName }, { packageName: pkgName }] : [])
            ];
            if (proof.superOfferId) {
                offerConditions.push({ superOfferId: proof.superOfferId });
            }

            if (targetUserIds.length > 0 && offerConditions.length > 0) {
                await ScreenshotProof.deleteMany({
                    _id: { $ne: proof._id },
                    userId: { $in: targetUserIds },
                    $or: offerConditions,
                    status: 'pending'
                });
            }
        } catch (_) { }

        // 1. Credit Coins in MongoDB User atomically
        const user = await User.findOneAndUpdate(
            {
                $or: [
                    { userId: proof.userId },
                    { userId: String(proof.userId).trim() },
                    ...(proof.userEmail ? [{ email: proof.userEmail }, { gmail: proof.userEmail }] : [])
                ]
            },
            { $inc: { coins: rewardCoins, totalCoins: rewardCoins } },
            { new: true }
        );

        if (user) {
            // 2. Create RewardHistory log
            const finalProvider = 'Super Offer Proof';
            const proofPkg = proof.packageName || (proof.offerId ? proof.offerId.replace('super_offer_', '') : '') || '';
            let proofSoId = proof.superOfferId || '';
            if (!proofSoId && (proofPkg || proof.userId)) {
                try {
                    const matchedHist = await SuperOfferHistory.findOne({
                        userId: proof.userId,
                        ...(proofPkg ? { packageName: proofPkg } : {}),
                        superOfferId: { $exists: true, $ne: '' }
                    }).sort({ createdAt: -1 }).lean();
                    if (matchedHist && matchedHist.superOfferId) {
                        proofSoId = matchedHist.superOfferId;
                    }
                } catch (_) { }
            }

            await RewardHistory.create({
                appName: proof.appName || user.appName || 'Super Offer',
                userId: user.userId || proof.userId,
                provider: finalProvider,
                coins: rewardCoins,
                gems: 0,
                rewardType: 'coin',
                orderId: 'SOP_' + Date.now() + '_' + Math.random().toString(36).substring(2, 6),
                offerId: proof.superOfferId || proof.offerId || (proof.offerId ? proof.offerId.replace('super_offer_', '') : ''),
                superOfferId: proofSoId || proof.superOfferId || null,
                packageName: proofPkg || null,
                createdAt: new Date(),
            });

            // 3. Send Notification to User via sendNotificationViaApi
            try {
                if (typeof sendNotificationViaApi === 'function') {
                    await sendNotificationViaApi({
                        title: 'Super Offer Approved! 🎉',
                        body: `Your Super Offer was approved! +${rewardCoins} Coins added to your wallet.`,
                        userId: String(user.userId || proof.userId).trim(),
                        data: {
                            type: 'super_offer',
                            packageName: proof.offerId ? proof.offerId.replace('super_offer_', '') : '',
                            coins: String(rewardCoins),
                        }
                    });
                }
            } catch (notifErr) {
                console.error('⚠️ Notification error on proof approve:', notifErr.message);
            }
        }

        // 4. Update SuperOfferHistory
        try {
            const pkgName = proof.offerId ? proof.offerId.replace('super_offer_', '') : (proof.packageName || '');
            const targetUserIds = [proof.userId, String(proof.userId).trim(), ...(proof.userEmail ? [proof.userEmail] : [])].filter(Boolean);
            const historyUpdateQuery = {
                userId: { $in: targetUserIds },
                stepType: 'screenshot'
            };
            if (proof.superOfferId) {
                historyUpdateQuery.superOfferId = proof.superOfferId;
            } else if (pkgName) {
                historyUpdateQuery.$or = [{ packageName: pkgName }, { offerId: 'super_offer_' + pkgName }, { offerId: pkgName }];
            }

            await SuperOfferHistory.updateMany(
                historyUpdateQuery,
                {
                    $set: {
                        status: 'approved',
                        coins: rewardCoins,
                        rejectionReason: '',
                        reviewedAt: new Date(),
                        reviewedBy: req.admin?.username || 'admin',
                        completedAt: new Date()
                    }
                }
            );
        } catch (hErr) {
            console.error('⚠️ SuperOfferHistory update error:', hErr.message);
        }

        return res.json({ success: true, message: `Proof approved! +${rewardCoins} coins credited to user.` });
    } catch (err) {
        console.error('🔥 Error approving super offer screenshot proof:', err);
        return res.status(500).json({ success: false, message: 'Server error' });
    }
});

// REJECT SUPER OFFER SCREENSHOT PROOF
router.post('/admin/super-offer/reject-proof/:id', adminAuth, async (req, res) => {
    try {
        await connectMongo();
        const proofId = req.params.id;
        const reason = String(req.body.reason || 'Screenshot not valid or unreadable').trim();

        let proof = null;
        if (mongoose.Types.ObjectId.isValid(proofId)) {
            proof = await ScreenshotProof.findById(proofId);
        }
        if (!proof) {
            proof = await ScreenshotProof.findOne({
                $or: [
                    { offerId: proofId },
                    { offerId: 'super_offer_' + proofId },
                    { packageName: proofId }
                ]
            }).sort({ createdAt: -1 });
        }
        if (!proof) return res.status(404).json({ success: false, message: 'Proof not found' });

        proof.status = 'rejected';
        proof.rejectionReason = reason;
        proof.reviewedAt = new Date();
        proof.reviewedBy = req.admin?.username || 'admin';
        await proof.save();

        try {
            const pkgName = proof.offerId ? proof.offerId.replace('super_offer_', '') : (proof.packageName || '');
            const targetUserIds = [proof.userId, String(proof.userId).trim(), ...(proof.userEmail ? [proof.userEmail] : [])].filter(Boolean);
            const offerConditions = [
                ...(pkgName ? [{ offerId: 'super_offer_' + pkgName }, { offerId: pkgName }, { packageName: pkgName }] : [])
            ];
            if (proof.superOfferId) {
                offerConditions.push({ superOfferId: proof.superOfferId });
            }

            if (targetUserIds.length > 0 && offerConditions.length > 0) {
                await ScreenshotProof.deleteMany({
                    _id: { $ne: proof._id },
                    userId: { $in: targetUserIds },
                    $or: offerConditions,
                    status: 'pending'
                });
            }
        } catch (_) { }

        // Update SuperOfferHistory
        try {
            const pkgName = proof.offerId ? proof.offerId.replace('super_offer_', '') : (proof.packageName || '');
            const targetUserIds = [proof.userId, String(proof.userId).trim(), ...(proof.userEmail ? [proof.userEmail] : [])].filter(Boolean);
            const historyUpdateQuery = {
                userId: { $in: targetUserIds },
                stepType: 'screenshot'
            };
            if (proof.superOfferId) {
                historyUpdateQuery.superOfferId = proof.superOfferId;
            } else if (pkgName) {
                historyUpdateQuery.$or = [{ packageName: pkgName }, { offerId: 'super_offer_' + pkgName }, { offerId: pkgName }];
            }

            await SuperOfferHistory.updateMany(
                historyUpdateQuery,
                {
                    $set: {
                        status: 'rejected',
                        rejectionReason: reason,
                        reviewedAt: new Date(),
                        reviewedBy: req.admin?.username || 'admin'
                    }
                }
            );
        } catch (hErr) { }

        // Send Rejection Notification to User
        try {
            if (typeof sendNotificationViaApi === 'function') {
                await sendNotificationViaApi({
                    title: 'Proof Verification Rejected ❌',
                    body: `Your proof was rejected: ${reason}`,
                    userId: String(proof.userId).trim(),
                    data: {
                        type: 'super_offer_rejected',
                        rejectionReason: reason,
                    }
                });
            }
        } catch (notifErr) {
            console.error('⚠️ Notification error on proof reject:', notifErr.message);
        }

        return res.json({ success: true, message: 'Proof marked as rejected.' });
    } catch (err) {
        console.error('🔥 Error rejecting super offer screenshot proof:', err);
        return res.status(500).json({ success: false, message: 'Server error' });
    }
});

// DELETE SUPER OFFER SCREENSHOT PROOF (REFUND & DEDUCT OR DIRECT DELETE)
router.post('/admin/super-offer/delete-proof/:id', adminAuth, async (req, res) => {
    try {
        await connectMongo();
        const proofId = req.params.id;
        const action = String(req.body.action || 'direct_delete').trim();
        const reason = String(req.body.reason || 'Wrong App Installed').trim();

        const proof = await ScreenshotProof.findById(proofId);
        if (!proof) {
            return res.status(404).json({ success: false, message: 'Proof not found' });
        }

        const pkgName = proof.offerId ? proof.offerId.replace('super_offer_', '') : (proof.packageName || '');
        const appName = proof.appName || pkgName || 'Super Offer';
        const userId = proof.userId;
        const uidList = [userId, String(userId).trim(), ...(proof.userEmail ? [proof.userEmail] : [])].filter(Boolean);

        let totalCoinsDeducted = 0;
        let totalGemsRefunded = 0;
        let rejectedRedeemCount = 0;

        // If action is refund_deduct (Wrong App Installed flow)
        if (action === 'refund_deduct') {
            const validObjectIds = uidList.filter(id => mongoose.Types.ObjectId.isValid(id)).map(id => new mongoose.Types.ObjectId(id));
            let user = await User.findOne({
                $or: [
                    { userId: { $in: uidList } },
                    { email: { $in: uidList } },
                    { gmail: { $in: uidList } },
                    ...(validObjectIds.length > 0 ? [{ _id: { $in: validObjectIds } }] : [])
                ]
            });

            if (user) {
                // 1. Calculate coins earned by this user for this offer
                const rewardDocs = await RewardHistory.find({
                    userId: { $in: uidList },
                    provider: { $in: ['Super Offer', 'Super Offer Proof', 'Super Offer Usage', 'Daily Usage Reward', 'Super Offer App', 'Super Offer Proof Step 2'] },
                    $or: [
                        { appName: pkgName },
                        { appName: appName },
                        { packageName: pkgName },
                        { appName: { $regex: new RegExp(`^${pkgName.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}$`, 'i') } },
                        { appName: { $regex: new RegExp(`^${appName.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}$`, 'i') } }
                    ],
                    coins: { $gt: 0 }
                }).lean();

                let totalCoinsEarned = rewardDocs.reduce((acc, r) => acc + (Number(r.coins) || 0), 0);
                if (totalCoinsEarned === 0) {
                    const earnedHistories = await SuperOfferHistory.find({
                        userId: { $in: uidList },
                        $or: [
                            ...(pkgName ? [{ packageName: pkgName }, { offerId: 'super_offer_' + pkgName }, { offerId: pkgName }] : []),
                            { appName: appName }
                        ],
                        stepType: { $ne: 'deduction' },
                        status: { $in: ['completed', 'approved'] },
                        coins: { $gt: 0 }
                    }).lean();
                    totalCoinsEarned = earnedHistories.reduce((acc, h) => acc + (Number(h.coins) || 0), 0);
                }
                if (totalCoinsEarned === 0 && (proof.status === 'approved' || proof.status === 'completed')) {
                    totalCoinsEarned = Number(proof.coins) || 0;
                }

                // 2. Calculate gems to refund
                let gemsToRefund = Number(proof.configSnapshot?.gemsRequired ||
                    proof.configSnapshot?.unlockGems ||
                    proof.configSnapshot?.gemsDeducted ||
                    proof.configSnapshot?.gems ||
                    user?.superOfferGemsRequired ||
                    0);
                if (!gemsToRefund || gemsToRefund <= 0) {
                    const appDataDoc = await AppData.findOne({ key: 'appData' }).lean();
                    gemsToRefund = Number(appDataDoc?.config?.superOfferConfig?.gemsRequired) || 28;
                }

                // 3. Reject pending payouts ONLY IF user wallet coins < totalCoinsEarned
                if (Number(user.coins || 0) < totalCoinsEarned) {
                    try {
                        const { rejectPendingPayoutsForUser } = require('../services/superOfferDeductionService');
                        const payoutReason = `${reason}: Super Offer (${appName}) rejected. Payment declined.`;
                        const pRes = await rejectPendingPayoutsForUser(uidList, payoutReason, user.email || proof.userEmail, String(user.userId || userId));
                        rejectedRedeemCount = pRes.rejectedCount;

                        const refreshedUser = await User.findById(user._id).select('coins').lean();
                        if (refreshedUser) {
                            user.coins = refreshedUser.coins;
                        }
                    } catch (pErr) {
                        console.error('⚠️ Error rejecting pending payouts:', pErr);
                    }
                }

                // 4. Deduct coins from user
                if (totalCoinsEarned > 0) {
                    await User.updateOne(
                        { _id: user._id },
                        {
                            $inc: {
                                coins: -totalCoinsEarned,
                                totalCoins: -totalCoinsEarned
                            },
                            $set: { lastActiveAt: new Date() }
                        }
                    );
                    const refUser = await User.findById(user._id).select('coins').lean();
                    if (refUser && refUser.coins < 0) {
                        await User.updateOne({ _id: user._id }, { $set: { coins: 0 } });
                    }

                    const deductOrderId = 'SO_DEDUCT_' + Date.now() + '_' + Math.random().toString(36).substring(2, 7);
                    await RewardHistory.create({
                        appName: appName,
                        userId: String(user.userId || userId).trim(),
                        provider: 'Super Offer Rejected',
                        coins: -totalCoinsEarned,
                        rewardType: 'coin',
                        orderId: deductOrderId,
                        reason: `${reason}: Coins Deducted`,
                        timestamp: new Date()
                    });
                    totalCoinsDeducted = totalCoinsEarned;
                }

                // 5. Refund gems to user
                if (gemsToRefund > 0) {
                    await User.updateOne(
                        { _id: user._id },
                        {
                            $inc: { gems: gemsToRefund },
                            $set: {
                                isSuperOfferUnlocked: false,
                                superOfferUnlockedAt: null
                            }
                        }
                    );

                    await RewardHistory.create({
                        appName: appName,
                        userId: String(user.userId || userId).trim(),
                        provider: 'Super Offer Gem Refund',
                        gems: gemsToRefund,
                        coins: 0,
                        rewardType: 'gem',
                        reason: `${reason}: Gems Refunded`,
                        timestamp: new Date()
                    });
                    totalGemsRefunded = gemsToRefund;
                }

                // 6. Send push notification to user
                try {
                    if (typeof sendNotificationViaApi === 'function') {
                        let notifBody = `${reason}. Offer rejected.`;
                        if (totalCoinsDeducted > 0 && totalGemsRefunded > 0) {
                            notifBody = `Wrong App Installed! ${totalCoinsDeducted} coins deducted & ${totalGemsRefunded} gems refunded to your account.`;
                        } else if (totalGemsRefunded > 0) {
                            notifBody = `Wrong App Installed! ${totalGemsRefunded} gems have been refunded to your wallet.`;
                        } else if (totalCoinsDeducted > 0) {
                            notifBody = `Wrong App Installed! ${totalCoinsDeducted} coins deducted from your wallet.`;
                        }

                        await sendNotificationViaApi({
                            title: 'Super Offer Rejected & Gems Refunded ⚠️',
                            body: notifBody,
                            userId: String(user.userId || userId).trim(),
                            data: {
                                type: 'super_offer_rejected_refund',
                                packageName: pkgName,
                                coinsDeducted: String(totalCoinsDeducted),
                                gemsRefunded: String(totalGemsRefunded)
                            }
                        });
                    }
                } catch (notifErr) {
                    console.error('⚠️ Notification error on delete/refund:', notifErr.message);
                }

                // 7. Log deduction in SuperOfferHistory & mark previous records as removed
                try {
                    const soId = (proof.superOfferId || '').trim();
                    await SuperOfferHistory.create({
                        userId: String(user.userId || userId).trim(),
                        userEmail: user.email || proof.userEmail || '',
                        superOfferId: soId,
                        packageName: pkgName,
                        appName: appName,
                        stepNumber: 0,
                        stepName: 'Coins Deducted & Gems Refunded',
                        stepType: 'deduction',
                        status: 'removed',
                        coins: -totalCoinsDeducted,
                        gems: totalGemsRefunded,
                        rejectionReason: `${reason} (${totalCoinsDeducted} coins deducted, ${totalGemsRefunded} gems refunded)`,
                        createdAt: new Date(),
                        removedAt: new Date()
                    });

                    // Mark all existing history records for this offer session as removed so it disappears from pending offers
                    const historyFilter = {
                        userId: { $in: uidList },
                        $or: [
                            ...(soId ? [{ superOfferId: soId }] : []),
                            ...(pkgName ? [{ packageName: pkgName }, { offerId: 'super_offer_' + pkgName }, { offerId: pkgName }] : []),
                            { appName: appName }
                        ]
                    };
                    await SuperOfferHistory.updateMany(historyFilter, {
                        $set: {
                            status: 'removed',
                            removedAt: new Date(),
                            rejectionReason: `${reason}: Offer removed & refunded`
                        }
                    });

                    // Update snapshot so Redis & frontend state also marks this session as removed
                    try {
                        if (snapshotService && typeof snapshotService.closeActiveForUsers === 'function') {
                            await snapshotService.closeActiveForUsers(uidList, 'removed', pkgName).catch(() => { });
                        }
                        if (soId && snapshotService && typeof snapshotService.saveSnapshot === 'function') {
                            await snapshotService.saveSnapshot({
                                superOfferId: soId,
                                userId: String(user.userId || userId).trim(),
                                packageName: pkgName,
                                status: 'removed',
                                forceStatus: true
                            }).catch(() => { });
                        }
                    } catch (snapErr) { }
                } catch (shErr) { }
            }
        }

        // Delete physical screenshot file if exists
        try {
            const fs = require('fs');
            const path = require('path');
            const img = proof.imageUrl;
            if (img && typeof img === 'string') {
                if (img.startsWith('/uploads/') || img.startsWith('uploads/')) {
                    const cleanPath = img.startsWith('/') ? img.slice(1) : img;
                    const absPath = path.join(__dirname, '../public', cleanPath);
                    if (fs.existsSync(absPath)) {
                        fs.unlinkSync(absPath);
                    }
                }
            }
        } catch (fErr) { }

        // Delete ScreenshotProof record from DB
        await ScreenshotProof.findByIdAndDelete(proofId);

        let msg = 'Proof deleted successfully.';
        if (action === 'refund_deduct') {
            msg = `Proof deleted. ${totalCoinsDeducted} coins deducted, ${totalGemsRefunded} gems refunded to user.`;
            if (rejectedRedeemCount > 0) {
                msg += ` (${rejectedRedeemCount} pending payouts rejected due to insufficient coins).`;
            }
        }

        return res.json({
            success: true,
            message: msg,
            totalCoinsDeducted,
            totalGemsRefunded,
            rejectedRedeemCount
        });
    } catch (err) {
        console.error('🔥 Error in delete-proof:', err);
        return res.status(500).json({ success: false, message: 'Server error: ' + err.message });
    }
});

// DELETE ALL APPROVED SCREENSHOT IMAGES (FREES DISK SPACE FOR ALL APPROVED SUPER OFFER PROOFS)
router.post('/admin/super-offer/delete-approved-screenshots', adminAuth, async (req, res) => {
    try {
        await connectMongo();

        const fs = require('fs');
        const path = require('path');
        const uploadBaseDir = path.join(__dirname, '../public');

        // 1. Find all approved proofs with an imageUrl
        const proofs = await ScreenshotProof.find({
            status: 'approved',
            imageUrl: { $exists: true, $ne: '' }
        }).select('_id imageUrl').lean();

        if (!proofs.length) {
            return res.json({
                success: true,
                message: 'No approved screenshot files found to delete.',
                freedFiles: 0,
                modifiedCount: 0
            });
        }

        // 2. Protect any image path that is still referenced by pending proofs
        const pendingProofs = await ScreenshotProof.find({
            status: 'pending',
            imageUrl: { $exists: true, $ne: '' }
        }).select('imageUrl').lean();
        const protectedPaths = new Set(pendingProofs.map(p => String(p.imageUrl || '').trim()).filter(Boolean));

        let freedFiles = 0;
        let bytesFreed = 0;
        const proofIds = [];

        for (const proof of proofs) {
            proofIds.push(proof._id);
            const img = proof.imageUrl;
            if (!img || typeof img !== 'string') continue;

            if (protectedPaths.has(img.trim())) continue;

            if (img.startsWith('/uploads/') || img.startsWith('uploads/')) {
                const cleanPath = img.startsWith('/') ? img.slice(1) : img;
                const absPath = path.join(uploadBaseDir, cleanPath);
                try {
                    if (fs.existsSync(absPath)) {
                        const stats = fs.statSync(absPath);
                        bytesFreed += stats.size;
                        fs.unlinkSync(absPath);
                        freedFiles++;
                    }
                } catch (e) {
                    console.warn('⚠️ Could not unlink approved screenshot:', absPath, e.message);
                }
            }
        }

        // Reset imageUrl in DB for these approved proofs
        const updateRes = await ScreenshotProof.updateMany(
            { _id: { $in: proofIds } },
            { $set: { imageUrl: '' } }
        );

        // Also clean up SuperOfferHistory proofImageUrl for approved steps
        SuperOfferHistory.updateMany(
            { status: 'approved', proofImageUrl: { $exists: true, $ne: '' } },
            { $set: { proofImageUrl: '' } }
        ).catch(() => {});

        const mbFreed = (bytesFreed / (1024 * 1024)).toFixed(2);
        return res.json({
            success: true,
            message: `Successfully deleted ${freedFiles} approved screenshot files from disk (${mbFreed} MB freed). ${updateRes.modifiedCount} records updated.`,
            freedFiles,
            bytesFreed,
            modifiedCount: updateRes.modifiedCount
        });
    } catch (err) {
        console.error('🔥 Error deleting approved screenshots:', err);
        return res.status(500).json({ success: false, message: 'Server error: ' + err.message });
    }
});

// GET COUNT OF APPROVED SCREENSHOTS WITH IMAGES READY TO BE CLEANED
router.get('/admin/super-offer/approved-screenshots-count', adminAuth, async (req, res) => {
    try {
        await connectMongo();
        const count = await ScreenshotProof.countDocuments({
            status: 'approved',
            imageUrl: { $exists: true, $ne: '' }
        });
        return res.json({ success: true, count });
    } catch (err) {
        return res.status(500).json({ success: false, message: err.message, count: 0 });
    }
});

// DELETE SCREENSHOT IMAGES ONLY (FREES DISK SPACE WITHOUT BREAKING REWARDS)
router.post('/admin/super-offer/delete-screenshots', adminAuth, async (req, res) => {
    try {
        await connectMongo();
        const proofIds = Array.isArray(req.body.proofIds) ? req.body.proofIds.filter(Boolean) : [];
        if (!proofIds.length) {
            return res.status(400).json({ success: false, message: 'No proof IDs provided' });
        }

        const fs = require('fs');
        const path = require('path');
        const uploadBaseDir = path.join(__dirname, '../public');

        const proofs = await ScreenshotProof.find({ _id: { $in: proofIds } });
        let freedFiles = 0;

        for (const proof of proofs) {
            const img = proof.imageUrl;
            if (img && typeof img === 'string') {
                if (img.startsWith('/uploads/') || img.startsWith('uploads/')) {
                    const cleanPath = img.startsWith('/') ? img.slice(1) : img;
                    const absPath = path.join(uploadBaseDir, cleanPath);
                    try {
                        if (fs.existsSync(absPath)) {
                            fs.unlinkSync(absPath);
                            freedFiles++;
                        }
                    } catch (e) {
                        console.warn('⚠️ Could not delete screenshot file:', absPath, e.message);
                    }
                }
            }

            const pkgName = proof.offerId ? proof.offerId.replace('super_offer_', '') : '';
            await SuperOfferHistory.updateMany(
                {
                    userId: proof.userId,
                    $or: [{ packageName: pkgName }, { appName: proof.appName }],
                    stepType: 'screenshot'
                },
                { $set: { proofImageUrl: '' } }
            ).catch(() => { });
        }

        const updateRes = await ScreenshotProof.updateMany(
            { _id: { $in: proofIds } },
            { $set: { imageUrl: '' } }
        );

        return res.json({
            success: true,
            message: `Successfully deleted screenshots for ${updateRes.modifiedCount || proofs.length} proofs (${freedFiles} image files deleted from disk).`,
            freedFiles,
            modifiedCount: updateRes.modifiedCount
        });
    } catch (err) {
        console.error('🔥 Error deleting screenshots:', err);
        return res.status(500).json({ success: false, message: 'Server error: ' + err.message });
    }
});

// BULK DELETE SCREENSHOT PROOF RECORDS COMPLETELY
router.post('/admin/super-offer/bulk-delete-proofs', adminAuth, async (req, res) => {
    try {
        await connectMongo();
        const proofIds = Array.isArray(req.body.proofIds) ? req.body.proofIds.filter(Boolean) : [];
        if (!proofIds.length) {
            return res.status(400).json({ success: false, message: 'No proof IDs provided' });
        }

        const fs = require('fs');
        const path = require('path');
        const uploadBaseDir = path.join(__dirname, '../public');

        const proofs = await ScreenshotProof.find({ _id: { $in: proofIds } });

        for (const proof of proofs) {
            const img = proof.imageUrl;
            if (img && typeof img === 'string') {
                if (img.startsWith('/uploads/') || img.startsWith('uploads/')) {
                    const cleanPath = img.startsWith('/') ? img.slice(1) : img;
                    const absPath = path.join(uploadBaseDir, cleanPath);
                    try {
                        if (fs.existsSync(absPath)) {
                            fs.unlinkSync(absPath);
                        }
                    } catch (e) { }
                }
            }
        }

        const delRes = await ScreenshotProof.deleteMany({ _id: { $in: proofIds } });
        return res.json({
            success: true,
            message: `Successfully deleted ${delRes.deletedCount} proof records.`,
            count: delRes.deletedCount
        });
    } catch (err) {
        console.error('🔥 Error in bulk-delete-proofs:', err);
        return res.status(500).json({ success: false, message: 'Server error: ' + err.message });
    }
});

// BULK APPROVE SUPER OFFER SCREENSHOT PROOFS
router.post('/admin/super-offer/bulk-approve-proofs', adminAuth, async (req, res) => {
    try {
        await connectMongo();
        const pendingProofs = await ScreenshotProof.find({ status: 'pending' });
        if (!pendingProofs || pendingProofs.length === 0) {
            return res.json({ success: true, message: 'No pending proofs to approve', count: 0 });
        }

        const appDataDoc = await AppData.findOne({ key: 'appData' }).lean();
        const superOfferConfig = appDataDoc?.config?.superOfferConfig || {};
        const defaultCoins = Number(superOfferConfig.screenshotCoins) || 200;

        let approvedCount = 0;
        for (const proof of pendingProofs) {
            try {
                let rewardCoins = Number(proof.coins) || defaultCoins;
                proof.status = 'approved';
                proof.coins = rewardCoins;
                proof.reviewedAt = new Date();
                proof.reviewedBy = req.admin?.username || 'admin';
                await proof.save();

                const user = await User.findOneAndUpdate(
                    {
                        $or: [
                            { userId: proof.userId },
                            { userId: String(proof.userId).trim() },
                            ...(proof.userEmail ? [{ email: proof.userEmail }, { gmail: proof.userEmail }] : [])
                        ]
                    },
                    { $inc: { coins: rewardCoins, totalCoins: rewardCoins } },
                    { new: true }
                );

                if (user) {
                    await RewardHistory.create({
                        appName: proof.appName || user.appName || 'Super Offer',
                        userId: user.userId || proof.userId,
                        provider: 'Super Offer Proof',
                        coins: rewardCoins,
                        gems: 0,
                        rewardType: 'coin',
                        orderId: 'SOP_BULK_' + Date.now() + '_' + Math.random().toString(36).substring(2, 6),
                        offerId: proof.superOfferId || proof.offerId || (proof.offerId ? proof.offerId.replace('super_offer_', '') : ''),
                        superOfferId: proof.superOfferId || null,
                        createdAt: new Date(),
                    });

                    try {
                        if (typeof sendNotificationViaApi === 'function') {
                            await sendNotificationViaApi({
                                title: 'Super Offer Approved! 🎉',
                                body: `Your Super Offer for ${proof.appName || 'Super Offer'} was approved! +${rewardCoins} Coins added to your wallet.`,
                                userId: String(user.userId || proof.userId).trim(),
                                data: {
                                    type: 'super_offer',
                                    packageName: proof.offerId ? proof.offerId.replace('super_offer_', '') : '',
                                    coins: String(rewardCoins),
                                }
                            });
                        }
                    } catch (_) { }
                }

                const pkgName = proof.offerId ? proof.offerId.replace('super_offer_', '') : '';
                const bulkHistoryQuery = {
                    userId: proof.userId,
                    stepType: 'screenshot'
                };
                if (proof.superOfferId) {
                    bulkHistoryQuery.superOfferId = proof.superOfferId;
                } else {
                    bulkHistoryQuery.$or = [{ packageName: pkgName }, { appName: proof.appName }];
                }

                await SuperOfferHistory.updateMany(
                    bulkHistoryQuery,
                    {
                        $set: {
                            status: 'approved',
                            coins: rewardCoins,
                            reviewedAt: new Date(),
                            reviewedBy: req.admin?.username || 'admin',
                            completedAt: new Date()
                        }
                    }
                ).catch(() => { });

                approvedCount++;
            } catch (err) {
                console.error(`Error approving proof ${proof._id}:`, err);
            }
        }

        return res.json({ success: true, message: `Successfully approved ${approvedCount} proofs.`, count: approvedCount });
    } catch (err) {
        console.error('🔥 Error in bulk-approve-proofs:', err);
        return res.status(500).json({ success: false, message: 'Server error' });
    }
});

// BULK REJECT SUPER OFFER SCREENSHOT PROOFS
router.post('/admin/super-offer/bulk-reject-proofs', adminAuth, async (req, res) => {
    try {
        await connectMongo();
        const reason = String(req.body.reason || 'Screenshot not valid or unreadable').trim();
        const pendingProofs = await ScreenshotProof.find({ status: 'pending' });
        if (!pendingProofs || pendingProofs.length === 0) {
            return res.json({ success: true, message: 'No pending proofs to reject', count: 0 });
        }

        let rejectedCount = 0;
        for (const proof of pendingProofs) {
            try {
                proof.status = 'rejected';
                proof.rejectionReason = reason;
                proof.reviewedAt = new Date();
                proof.reviewedBy = req.admin?.username || 'admin';
                await proof.save();

                const pkgName = proof.offerId ? proof.offerId.replace('super_offer_', '') : '';
                await SuperOfferHistory.updateMany(
                    {
                        userId: proof.userId,
                        $or: [{ packageName: pkgName }, { appName: proof.appName }],
                        stepType: 'screenshot'
                    },
                    {
                        $set: {
                            status: 'rejected',
                            rejectionReason: reason,
                            reviewedAt: new Date(),
                            reviewedBy: req.admin?.username || 'admin'
                        }
                    }
                ).catch(() => { });

                try {
                    if (typeof sendNotificationViaApi === 'function') {
                        await sendNotificationViaApi({
                            title: 'Proof Verification Rejected ❌',
                            body: `Your proof was rejected: ${reason}`,
                            userId: String(proof.userId).trim(),
                            data: {
                                type: 'super_offer_rejected',
                                rejectionReason: reason,
                            }
                        });
                    }
                } catch (_) { }

                rejectedCount++;
            } catch (err) {
                console.error(`Error rejecting proof ${proof._id}:`, err);
            }
        }

        return res.json({ success: true, message: `Successfully rejected ${rejectedCount} proofs.`, count: rejectedCount });
    } catch (err) {
        console.error('🔥 Error in bulk-reject-proofs:', err);
        return res.status(500).json({ success: false, message: 'Server error' });
    }
});

// UPDATE USER SUPER OFFER COOLDOWN
router.post('/admin/super-offer/update-user-cooldown', adminAuth, async (req, res) => {
    try {
        await connectMongo();
        const { userId, gapMinutes, remainingMinutes, action } = req.body;
        if (!userId) {
            return res.status(400).json({ success: false, message: 'User ID is required' });
        }
        const user = await User.findOne({
            $or: [
                { userId: String(userId).trim() },
                { email: String(userId).trim() },
                { gmail: String(userId).trim() },
                { firebaseUid: String(userId).trim() }
            ]
        });
        if (!user) {
            return res.status(404).json({ success: false, message: 'User not found' });
        }

        const appDataDoc = await AppData.findOne({ key: 'appData' }).lean() || await AppData.findOne().lean();
        const superOfferConfig = appDataDoc?.config?.superOfferConfig || appDataDoc?.superOfferConfig || {};
        const defaultGap = Number(superOfferConfig?.gapMinutes || superOfferConfig?.hoursGap || 60);

        let effGap = user.superOfferGapMinutes !== undefined && user.superOfferGapMinutes !== null
            ? Number(user.superOfferGapMinutes)
            : defaultGap;

        if (gapMinutes !== undefined && gapMinutes !== null && !isNaN(Number(gapMinutes))) {
            effGap = Math.max(0, Number(gapMinutes));
            user.superOfferGapMinutes = effGap;
        }

        if (action === 'clear') {
            user.lastSuperOfferClaim = null;
            user.superOfferCooldownResetAt = new Date();
        } else if (action === 'set_remaining' && remainingMinutes !== undefined && !isNaN(Number(remainingMinutes))) {
            const remMins = Math.max(0, Number(remainingMinutes));
            if (remMins === 0) {
                user.lastSuperOfferClaim = null;
                user.superOfferCooldownResetAt = new Date();
            } else {
                const targetLastClaim = new Date(Date.now() - ((effGap - remMins) * 60 * 1000));
                user.lastSuperOfferClaim = targetLastClaim;
                user.superOfferCooldownResetAt = new Date(targetLastClaim.getTime() - 1000);
            }
        }

        await user.save();

        try {
            if (cacheService && cacheService.del) {
                await cacheService.del('so_user_' + user.userId);
                await cacheService.del('user_data_' + user.userId);
            }
        } catch (_) { }

        return res.json({
            success: true,
            message: 'Super offer cooldown updated successfully',
            cooldownInfo: {
                gapMinutes: effGap,
                lastClaim: user.lastSuperOfferClaim,
                isUnlocked: Boolean(user.isSuperOfferUnlocked)
            }
        });
    } catch (err) {
        console.error('🔥 Error updating user cooldown:', err);
        return res.status(500).json({ success: false, message: 'Server error: ' + err.message });
    }
});

// UPDATE INDIVIDUAL STEP STATUS & COOLDOWN FOR A USER SUPER OFFER
router.post('/admin/super-offer/update-step-cooldown', adminAuth, async (req, res) => {
    try {
        await connectMongo();
        const { userId, packageName, superOfferId, stepIndex, stepNumber, cooldownSeconds, stepStatus, creditCoins, action } = req.body;
        if (!userId || !packageName) {
            return res.status(400).json({ success: false, message: 'User ID and packageName are required' });
        }

        const user = await User.findOne({
            $or: [
                { userId: String(userId).trim() },
                { email: String(userId).trim() },
                { gmail: String(userId).trim() },
                { firebaseUid: String(userId).trim() }
            ]
        });
        if (!user) {
            return res.status(404).json({ success: false, message: 'User not found' });
        }

        const pkgTrimmed = String(packageName).trim();
        const reqSoId = String(superOfferId || '').trim();
        const sIdx = Number(stepIndex);
        const requestedStatus = (stepStatus !== undefined && stepStatus !== null && String(stepStatus).trim() !== '')
            ? String(stepStatus).toLowerCase().trim()
            : null;

        let newCooldownSec = Math.max(0, parseInt(cooldownSeconds, 10) || 0);
        if (action === 'clear' || requestedStatus === 'in_progress') {
            newCooldownSec = 0;
        }

        const normalizedUid = String(user.userId || userId).trim();
        const userEmail = String(user.email || user.gmail || '').trim();
        const uidList = [normalizedUid, user.email, user.gmail, user.firebaseUid].filter(Boolean);

        // Fetch global superOfferConfig as fallback if offer has no snapshot yet
        const appDataDoc = await AppData.findOne({ key: 'appData' }).lean() || await AppData.findOne({}).lean();
        const globalSoConfig = appDataDoc?.config?.superOfferConfig || appDataDoc?.superOfferConfig || {};

        // Resolve matching SuperOfferHistory documents for this user & offer
        let histories = await SuperOfferHistory.find({
            $or: [{ userId: { $in: uidList } }, { userEmail: { $in: uidList } }],
            ...(reqSoId ? { superOfferId: reqSoId } : { packageName: pkgTrimmed })
        }).sort({ createdAt: -1 });
        if (histories.length === 0 && reqSoId) {
            histories = await SuperOfferHistory.find({
                $or: [{ userId: { $in: uidList } }, { userEmail: { $in: uidList } }],
                packageName: pkgTrimmed
            }).sort({ createdAt: -1 });
        }

        let effectiveSoId = reqSoId || String(histories.find(h => h.superOfferId)?.superOfferId || '').trim();
        const SuperOfferSnapshot = require('../admin/models/superOfferSnapshot');

        let existingSnapDoc = null;
        if (effectiveSoId) {
            existingSnapDoc = await SuperOfferSnapshot.findOne({ superOfferId: effectiveSoId }).lean();
        }
        if (!existingSnapDoc) {
            existingSnapDoc = await SuperOfferSnapshot.findOne({
                userId: { $in: uidList },
                packageName: pkgTrimmed
            }).sort({ updatedAt: -1 }).lean();
            if (existingSnapDoc?.superOfferId && !effectiveSoId) {
                effectiveSoId = String(existingSnapDoc.superOfferId).trim();
            }
        }
        if (!effectiveSoId) {
            const proofDoc = await ScreenshotProof.findOne({
                $and: [
                    { $or: [{ userId: { $in: uidList } }, { userEmail: { $in: uidList } }] },
                    {
                        $or: [
                            { packageName: pkgTrimmed },
                            { offerId: 'super_offer_' + pkgTrimmed },
                            { offerId: pkgTrimmed }
                        ]
                    }
                ]
            }).sort({ createdAt: -1 }).lean();
            if (proofDoc?.superOfferId) {
                effectiveSoId = String(proofDoc.superOfferId).trim();
            }
        }
        if (!effectiveSoId) {
            effectiveSoId = snapshotService.genSoId(pkgTrimmed);
        }

        // Build base snapshot safely (isolated per offer)
        let baseSnap = (existingSnapDoc && existingSnapDoc.snapshot && typeof existingSnapDoc.snapshot === 'object')
            ? existingSnapDoc.snapshot
            : (histories.find(h => h.configSnapshot && typeof h.configSnapshot === 'object')?.configSnapshot || null);

        if (!baseSnap) {
            const activeSnap = await snapshotService.getActiveSnapshot(normalizedUid);
            if (activeSnap && (!activeSnap.packageName || activeSnap.packageName === pkgTrimmed)) {
                baseSnap = activeSnap;
            }
        }
        const workingSnap = JSON.parse(JSON.stringify(baseSnap || globalSoConfig || {}));
        workingSnap.superOfferId = effectiveSoId;
        workingSnap.packageName = workingSnap.packageName || pkgTrimmed;

        const offerAppName = String(
            workingSnap.appName ||
            existingSnapDoc?.appName ||
            histories.find(h => h.appName)?.appName ||
            pkgTrimmed
        ).trim();

        const activeMethod = Number(
            workingSnap.activeMethod ||
            histories.find(h => h.activeMethod)?.activeMethod ||
            globalSoConfig.activeMethod ||
            4
        );
        workingSnap.activeMethod = activeMethod;
        const isScreenshotOn = (activeMethod === 4) && (workingSnap.screenshotVerificationEnabled !== false);

        const fallbackUsageSteps = [
            { stepNumber: 1, name: 'Use App Step 1', minutes: 5, usageSeconds: 300, coins: 500, cooldownSeconds: 0, hoursGap: 0 },
            { stepNumber: 2, name: 'Use App Step 2', minutes: 5, usageSeconds: 300, coins: 500, cooldownSeconds: 86400, hoursGap: 86400 },
            { stepNumber: 3, name: 'Use App Step 3', minutes: 5, usageSeconds: 300, coins: 500, cooldownSeconds: 86400, hoursGap: 86400 }
        ];

        let sourceSteps = [];
        if (activeMethod === 4) {
            sourceSteps = (Array.isArray(workingSnap.usageStepsM4) && workingSnap.usageStepsM4.length > 0)
                ? workingSnap.usageStepsM4
                : ((Array.isArray(workingSnap.usageSteps) && workingSnap.usageSteps.length > 0)
                    ? workingSnap.usageSteps
                    : ((Array.isArray(globalSoConfig.usageStepsM4) && globalSoConfig.usageStepsM4.length > 0)
                        ? globalSoConfig.usageStepsM4
                        : (Array.isArray(globalSoConfig.usageSteps) && globalSoConfig.usageSteps.length > 0 ? globalSoConfig.usageSteps : fallbackUsageSteps)));
        } else {
            sourceSteps = (Array.isArray(workingSnap.usageStepsM3) && workingSnap.usageStepsM3.length > 0)
                ? workingSnap.usageStepsM3
                : ((Array.isArray(workingSnap.usageSteps) && workingSnap.usageSteps.length > 0)
                    ? workingSnap.usageSteps
                    : ((Array.isArray(globalSoConfig.usageStepsM3) && globalSoConfig.usageStepsM3.length > 0)
                        ? globalSoConfig.usageStepsM3
                        : (Array.isArray(globalSoConfig.usageSteps) && globalSoConfig.usageSteps.length > 0 ? globalSoConfig.usageSteps : fallbackUsageSteps)));
        }

        const steps = JSON.parse(JSON.stringify(sourceSteps));
        const usageStepNum = (sIdx >= 0) ? (sIdx + 1) : (Number(stepNumber) || 1);
        const overallStepNum = isScreenshotOn ? (sIdx + 3) : (sIdx + 2);

        const targetStep = (sIdx >= 0 && steps[sIdx])
            ? steps[sIdx]
            : steps.find(s => s && (Number(s.stepNumber) === usageStepNum || Number(s.stepNumber) === Number(stepNumber)));

        if (!targetStep) {
            return res.status(404).json({ success: false, message: 'Target usage step not found in offer configuration' });
        }

        const origTargetSec = Number(targetStep.targetUsageSeconds) > 0
            ? Number(targetStep.targetUsageSeconds)
            : (Number(targetStep.usageSeconds) > 0 ? Number(targetStep.usageSeconds) : ((Number(targetStep.minutes) || 5) * 60));

        targetStep.stepNumber = Number(targetStep.stepNumber) || usageStepNum;
        targetStep.cooldownSeconds = newCooldownSec;
        targetStep.hoursGap = newCooldownSec;
        targetStep.targetUsageSeconds = origTargetSec;
        targetStep.usageSeconds = origTargetSec;

        const stepNameStr = String(targetStep.name || `Use App Step ${usageStepNum}`).trim();
        const stepMatchOr = [
            { stepNumber: usageStepNum, stepType: { $in: ['usage', 'daily_usage'] } },
            { stepNumber: overallStepNum, stepType: { $in: ['usage', 'daily_usage'] } },
            { stepName: stepNameStr, stepType: { $in: ['usage', 'daily_usage'] } }
        ];
        const offerScopeFilter = effectiveSoId
            ? { $or: [{ superOfferId: effectiveSoId }, { superOfferId: { $in: ['', null] }, packageName: pkgTrimmed }] }
            : { packageName: pkgTrimmed };

        const now = new Date();
        let coinsCreditedNow = 0;

        if (requestedStatus === 'pending') {
            targetStep.completed = false;
            targetStep.isCompleted = false;
            targetStep.readyToClaim = false;
            targetStep.adminStatus = 'pending';
            targetStep.status = 'pending';
            targetStep.completedAt = null;
            targetStep.adminResetTs = Date.now();

            // Remove any usage completion / in_progress history for this specific step so user does it normally
            await SuperOfferHistory.deleteMany({
                $and: [
                    { $or: [{ userId: { $in: uidList } }, { userEmail: { $in: uidList } }] },
                    offerScopeFilter,
                    { $or: stepMatchOr }
                ]
            });

            // Reopen install step to in_progress if offer had previously been closed as completed
            await SuperOfferHistory.updateMany(
                {
                    $and: [
                        { $or: [{ userId: { $in: uidList } }, { userEmail: { $in: uidList } }] },
                        offerScopeFilter,
                        { stepType: 'install', status: 'completed' }
                    ]
                },
                { $set: { status: 'in_progress' } }
            ).catch(() => { });
        } else if (requestedStatus === 'in_progress') {
            targetStep.completed = false;
            targetStep.isCompleted = false;
            targetStep.readyToClaim = true;
            targetStep.adminStatus = 'in_progress';
            targetStep.status = 'in_progress';
            targetStep.completedAt = null;
            targetStep.cooldownSeconds = 0;
            targetStep.hoursGap = 0;

            const existingStepHistories = await SuperOfferHistory.find({
                $and: [
                    { $or: [{ userId: { $in: uidList } }, { userEmail: { $in: uidList } }] },
                    offerScopeFilter,
                    { $or: stepMatchOr }
                ]
            }).sort({ createdAt: -1 });

            if (existingStepHistories.length > 0) {
                const primary = existingStepHistories[0];
                primary.superOfferId = effectiveSoId;
                primary.stepNumber = usageStepNum;
                primary.stepName = stepNameStr;
                primary.stepType = 'usage';
                primary.status = 'in_progress';
                primary.coins = 0;
                primary.completedAt = null;
                await primary.save();
                if (existingStepHistories.length > 1) {
                    const dupIds = existingStepHistories.slice(1).map(d => d._id);
                    await SuperOfferHistory.deleteMany({ _id: { $in: dupIds } });
                }
            } else {
                await SuperOfferHistory.create({
                    userId: normalizedUid,
                    userEmail,
                    superOfferId: effectiveSoId,
                    packageName: pkgTrimmed,
                    appName: offerAppName,
                    activeMethod,
                    stepNumber: usageStepNum,
                    stepName: stepNameStr,
                    stepType: 'usage',
                    status: 'in_progress',
                    coins: 0,
                    usageMinutes: Number(targetStep.minutes) || Math.round(origTargetSec / 60) || 5,
                    isVerificationEnabled: isScreenshotOn,
                    completedAt: null,
                    createdAt: now
                });
            }

            await SuperOfferHistory.updateMany(
                {
                    $and: [
                        { $or: [{ userId: { $in: uidList } }, { userEmail: { $in: uidList } }] },
                        offerScopeFilter,
                        { stepType: 'install', status: 'completed' }
                    ]
                },
                { $set: { status: 'in_progress' } }
            ).catch(() => { });
        } else if (requestedStatus === 'completed' || requestedStatus === 'claimed') {
            const stepReward = Number(targetStep.coins || targetStep.reward || 0);
            targetStep.completed = true;
            targetStep.isCompleted = true;
            targetStep.readyToClaim = false;
            targetStep.adminStatus = 'completed';
            targetStep.status = 'completed';
            targetStep.completedAt = targetStep.completedAt || now;

            const existingStepHistories = await SuperOfferHistory.find({
                $and: [
                    { $or: [{ userId: { $in: uidList } }, { userEmail: { $in: uidList } }] },
                    offerScopeFilter,
                    { $or: stepMatchOr }
                ]
            }).sort({ createdAt: -1 });

            const alreadyRewardedInHistory = existingStepHistories.find(
                h => (h.status === 'completed' || h.status === 'approved') && Number(h.coins) > 0
            );
            const alreadyRewardedOrderPrefix = `SOU_ADM_${effectiveSoId}_S${usageStepNum}`;
            const alreadyRewardedInWallet = await RewardHistory.findOne({
                userId: { $in: uidList },
                orderId: alreadyRewardedOrderPrefix
            }).lean();

            const shouldCredit = (creditCoins !== false) && !alreadyRewardedInHistory && !alreadyRewardedInWallet && stepReward > 0;
            if (shouldCredit) {
                coinsCreditedNow = stepReward;
                user.coins = (Number(user.coins) || 0) + coinsCreditedNow;
                user.totalCoins = (Number(user.totalCoins) || 0) + coinsCreditedNow;
            }

            const finalRecordedCoins = alreadyRewardedInHistory
                ? Number(alreadyRewardedInHistory.coins)
                : coinsCreditedNow;

            if (existingStepHistories.length > 0) {
                const primary = existingStepHistories[0];
                primary.superOfferId = effectiveSoId;
                primary.stepNumber = usageStepNum;
                primary.stepName = stepNameStr;
                primary.stepType = 'usage';
                primary.status = 'completed';
                primary.coins = finalRecordedCoins;
                primary.completedAt = primary.completedAt || now;
                await primary.save();
                if (existingStepHistories.length > 1) {
                    const dupIds = existingStepHistories.slice(1).map(d => d._id);
                    await SuperOfferHistory.deleteMany({ _id: { $in: dupIds } });
                }
            } else {
                await SuperOfferHistory.create({
                    userId: normalizedUid,
                    userEmail,
                    superOfferId: effectiveSoId,
                    packageName: pkgTrimmed,
                    appName: offerAppName,
                    activeMethod,
                    stepNumber: usageStepNum,
                    stepName: stepNameStr,
                    stepType: 'usage',
                    status: 'completed',
                    coins: finalRecordedCoins,
                    usageMinutes: Number(targetStep.minutes) || Math.round(origTargetSec / 60) || 5,
                    isVerificationEnabled: isScreenshotOn,
                    completedAt: now,
                    createdAt: now
                });
            }

            if (coinsCreditedNow > 0) {
                const allDonePreview = steps.every((stItem, idxItem) => {
                    if (idxItem === sIdx) return true;
                    return Boolean(stItem.completed === true || stItem.isCompleted === true || stItem.status === 'completed' || stItem.status === 'skipped');
                });
                await RewardHistory.create({
                    appName: offerAppName,
                    userId: normalizedUid,
                    provider: allDonePreview ? 'Super Offer' : 'Super Offer Usage',
                    coins: coinsCreditedNow,
                    gems: 0,
                    rewardType: 'coin',
                    orderId: alreadyRewardedOrderPrefix,
                    offerId: effectiveSoId || pkgTrimmed,
                    superOfferId: effectiveSoId || null,
                    timestamp: now,
                    createdAt: now
                });
            }
        }

        // Sync updated steps array across all step keys in snapshot so no route reads stale steps
        workingSnap.usageSteps = steps;
        if (activeMethod === 4 && Array.isArray(workingSnap.usageStepsM4)) {
            workingSnap.usageStepsM4 = steps;
        }
        if (activeMethod === 3 && Array.isArray(workingSnap.usageStepsM3)) {
            workingSnap.usageStepsM3 = steps;
        }
        if (Array.isArray(workingSnap.allUsageSteps)) {
            workingSnap.allUsageSteps = steps;
        }

        // Check whether all usage steps are now completed
        const completedUsageHistoriesNow = await SuperOfferHistory.find({
            $and: [
                { $or: [{ userId: { $in: uidList } }, { userEmail: { $in: uidList } }] },
                offerScopeFilter,
                { stepType: { $in: ['usage', 'daily_usage'] } },
                { status: { $in: ['completed', 'approved', 'skipped'] } }
            ]
        }).lean();

        const isAllUsageDoneNow = steps.length > 0 && steps.every((stItem, idxItem) => {
            if (stItem.completed === true || stItem.isCompleted === true || stItem.status === 'completed' || stItem.status === 'skipped') {
                return true;
            }
            const uNum = Number(stItem.stepNumber) || (idxItem + 1);
            const oNum = isScreenshotOn ? (idxItem + 3) : (idxItem + 2);
            return completedUsageHistoriesNow.some(h => h.stepNumber === uNum || h.stepNumber === oNum);
        });

        let proofApprovedNow = true;
        if (isScreenshotOn) {
            const proofDoc = await ScreenshotProof.findOne({
                $or: [{ userId: { $in: uidList } }, { userEmail: { $in: uidList } }],
                $and: [{
                    $or: [
                        ...(effectiveSoId ? [{ superOfferId: effectiveSoId }] : []),
                        { packageName: pkgTrimmed },
                        { offerId: 'super_offer_' + pkgTrimmed },
                        { offerId: pkgTrimmed }
                    ]
                }]
            }).sort({ createdAt: -1 }).lean();
            proofApprovedNow = Boolean(proofDoc && (proofDoc.status === 'approved' || proofDoc.status === 'completed'));
        }

        const isOfferFullyDone = isAllUsageDoneNow && (!isScreenshotOn || proofApprovedNow);
        const snapTargetStatus = isOfferFullyDone ? 'completed' : 'active';

        await snapshotService.saveSnapshot({
            superOfferId: effectiveSoId,
            userId: normalizedUid,
            userEmail,
            packageName: pkgTrimmed,
            appName: offerAppName,
            snapshot: workingSnap,
            status: snapTargetStatus,
            forceStatus: true
        });

        // Ensure all history records for this offer carry effectiveSoId (or legacy configSnapshot)
        await SuperOfferHistory.updateMany(
            {
                $and: [
                    { $or: [{ userId: { $in: uidList } }, { userEmail: { $in: uidList } }] },
                    offerScopeFilter
                ]
            },
            {
                $set: {
                    superOfferId: effectiveSoId,
                    configSnapshot: workingSnap
                }
            }
        ).catch(() => { });

        if (isOfferFullyDone && requestedStatus === 'completed') {
            if (existingSnapDoc?.status !== 'completed') {
                const istNow = new Date(now.getTime() + (5.5 * 60 * 60 * 1000));
                user.isSuperOfferUnlocked = false;
                user.superOfferUnlockedAt = null;
                user.lastSuperOfferClaim = now;
                user.superOfferClaimsToday = (Number(user.superOfferClaimsToday) || 0) + 1;
                user.completedSuperOffers = (Number(user.completedSuperOffers) || 0) + 1;
                user.superOfferAssignedDateStr = istNow.toISOString().split('T')[0];
            }
            await SuperOfferHistory.updateMany(
                {
                    $and: [
                        { $or: [{ userId: { $in: uidList } }, { userEmail: { $in: uidList } }] },
                        { superOfferId: effectiveSoId },
                        { stepType: 'install' }
                    ]
                },
                { $set: { status: 'completed', completedAt: now } }
            ).catch(() => { });
        }

        if (action === 'clear' || newCooldownSec === 0) {
            user.superOfferCooldownResetAt = new Date();
        }
        await user.save();

        // Invalidate Redis cache
        try {
            if (cacheService && cacheService.del) {
                await cacheService.del('so_user_' + user.userId);
                await cacheService.del('user_data_' + user.userId);
            }
        } catch (_) { }

        let statusMsg = `Step cooldown updated to ${newCooldownSec}s`;
        if (requestedStatus === 'in_progress') {
            statusMsg = 'Step moved to In Progress (100% usage filled & ready to claim)';
        } else if (requestedStatus === 'completed' || requestedStatus === 'claimed') {
            statusMsg = coinsCreditedNow > 0
                ? `Step marked Claimed (+${coinsCreditedNow} Coins credited to wallet)`
                : 'Step marked Claimed (Completed)';
        } else if (requestedStatus === 'pending') {
            statusMsg = `Step set to Pending (Cooldown: ${newCooldownSec}s)`;
        }

        return res.json({
            success: true,
            message: statusMsg,
            superOfferId: effectiveSoId,
            stepIndex: sIdx,
            stepNumber: Number(stepNumber),
            stepStatus: requestedStatus || targetStep.status || 'pending',
            cooldownSeconds: newCooldownSec,
            coinsCredited: coinsCreditedNow
        });
    } catch (err) {
        console.error('🔥 Error updating step status/cooldown:', err);
        return res.status(500).json({ success: false, message: 'Server error: ' + err.message });
    }
});

// GET USER SUPER OFFER HISTORY (For User Activity Screen)
router.get('/admin/user-super-offer-history/:userId', adminAuth, async (req, res) => {
    try {
        await connectMongo();
        const targetUserId = req.params.userId;
        const start = req.query.start;
        const end = req.query.end;
        const status = req.query.status;

        // Fetch superOfferConfig early so it is available for all computations
        let appDataDoc = await AppData.findOne({ key: 'appData' }).lean();
        if (!appDataDoc) {
            appDataDoc = await AppData.findOne({}).lean();
        }
        const superOfferConfig = (appDataDoc && appDataDoc.config && appDataDoc.config.superOfferConfig)
            ? appDataDoc.config.superOfferConfig
            : (appDataDoc && appDataDoc.superOfferConfig ? appDataDoc.superOfferConfig : {});

        // 1. Resolve all possible user identifiers (userId, email, gmail, firebaseUid, referralCode)
        const trimmedTarget = String(targetUserId || '').trim();
        const orConditions = [
            { userId: trimmedTarget },
            { firebaseUid: trimmedTarget },
            { email: trimmedTarget.toLowerCase() },
            { gmail: trimmedTarget.toLowerCase() },
            { referralCode: trimmedTarget },
            { referralCode: trimmedTarget.toUpperCase() },
            { referCode: trimmedTarget },
            { referCode: trimmedTarget.toUpperCase() }
        ];
        if (mongoose.Types.ObjectId.isValid(trimmedTarget)) {
            orConditions.push({ _id: new mongoose.Types.ObjectId(trimmedTarget) });
        }
        const userDoc = await User.findOne({ $or: orConditions }).lean();

        const uidList = [trimmedTarget];
        if (userDoc) {
            if (userDoc.userId) {
                uidList.push(userDoc.userId);
                uidList.push(String(userDoc.userId).trim());
            }
            if (userDoc.firebaseUid) uidList.push(userDoc.firebaseUid);
            if (userDoc.email) uidList.push(userDoc.email);
            if (userDoc.gmail) uidList.push(userDoc.gmail);
        }

        const userQuery = {
            $or: [
                { userId: { $in: uidList } },
                { userEmail: { $in: uidList } }
            ]
        };

        if (start && end) {
            const startDate = new Date(`${String(start).trim()}T00:00:00.000+05:30`);
            const endDate = new Date(`${String(end).trim()}T23:59:59.999+05:30`);
            if (!Number.isNaN(startDate.getTime()) && !Number.isNaN(endDate.getTime())) {
                userQuery.createdAt = { $gte: startDate, $lte: endDate };
            }
        }

        // 2. Fetch SuperOfferHistory records
        let history = await SuperOfferHistory.find(userQuery).sort({ createdAt: -1 }).lean();

        // 2b. Fetch proof rewards from RewardHistory to accurately know which proofs were actually rewarded
        const rewardedProofs = await RewardHistory.find({
            userId: { $in: uidList },
            provider: { $in: ['Super Offer Proof', 'Super Offer Proof Step 2'] },
            coins: { $gt: 0 }
        }).lean();

        // 3. Also fetch ScreenshotProof records for this user & merge pending/approved/rejected proofs
        const proofQuery = {
            $or: [
                { userId: { $in: uidList } },
                { userEmail: { $in: uidList } }
            ]
        };
        if (start && end) {
            const startDate = new Date(`${String(start).trim()}T00:00:00.000+05:30`);
            const endDate = new Date(`${String(end).trim()}T23:59:59.999+05:30`);
            if (!Number.isNaN(startDate.getTime()) && !Number.isNaN(endDate.getTime())) {
                proofQuery.createdAt = { $gte: startDate, $lte: endDate };
            }
        }
        const proofs = await ScreenshotProof.find(proofQuery).sort({ createdAt: -1 }).lean();

        for (const p of proofs) {
            const pkgName = p.offerId ? p.offerId.replace('super_offer_', '') : p.appName || '';
            const pSoId = (p.superOfferId || '').trim();
            const exists = history.some(h => {
                const hSoId = (h.superOfferId || '').trim();
                if (pSoId && hSoId) return pSoId === hSoId && (h.status === p.status || h.status === 'pending_proof');
                return (h.packageName === pkgName || h.offerId === p.offerId) && (h.status === p.status || h.status === 'pending_proof');
            });
            if (!exists) {
                history.push({
                    _id: p._id,
                    userId: p.userId,
                    superOfferId: pSoId,
                    packageName: pkgName,
                    appName: p.appName || 'Super Offer',
                    stepNumber: 2,
                    stepName: 'Screenshot Proof',
                    stepType: 'screenshot',
                    status: p.status === 'pending' ? 'pending_proof' : p.status,
                    coins: p.coins || 0,
                    proofImageUrl: p.imageUrl || '',
                    rejectionReason: sanitizeSoRejectionReason(p.rejectionReason),
                    createdAt: p.createdAt,
                });
            }
        }
        history.sort((a, b) => new Date(b.createdAt || 0) - new Date(a.createdAt || 0));

        // 4. Fallback to RewardHistory if no history found
        if (history.length === 0 && (!status || status === 'all' || status === 'completed')) {
            const rewardQuery = {
                $or: [
                    { userId: { $in: uidList } }
                ],
                provider: 'Super Offer',
            };
            if (start && end) {
                const startDate = new Date(`${String(start).trim()}T00:00:00.000+05:30`);
                const endDate = new Date(`${String(end).trim()}T23:59:59.999+05:30`);
                if (!Number.isNaN(startDate.getTime()) && !Number.isNaN(endDate.getTime())) {
                    rewardQuery.createdAt = { $gte: startDate, $lte: endDate };
                }
            }
            const rewards = await RewardHistory.find(rewardQuery).sort({ createdAt: -1 }).lean();
            if (rewards.length > 0) {
                history = rewards.map((r) => ({
                    _id: r._id,
                    userId: r.userId,
                    packageName: r.appName || 'Super Offer App',
                    appName: r.appName || 'Super Offer',
                    stepNumber: 1,
                    stepName: 'Install App',
                    stepType: 'install',
                    status: 'completed',
                    coins: r.coins || 0,
                    usageMinutes: 2,
                    createdAt: r.createdAt,
                    completedAt: r.createdAt
                }));
            }
        }

        // 5. Build Completed, Pending, Removed & Uninstalled Offers
        const pendingApps = [];
        const completedApps = [];
        const removedApps = [];
        const uninstalledApps = [];
        const appMap = new Map();

        history.forEach(h => {
            const pkg = (h.packageName || h.appName || 'super_offer_app').trim();
            const soId = (h.superOfferId || '').trim();

            let targetKey = soId;
            if (!targetKey || !appMap.has(targetKey)) {
                for (const [key, app] of appMap.entries()) {
                    if (soId && app.superOfferId && app.superOfferId === soId) {
                        targetKey = key;
                        break;
                    }
                    if (soId || app.superOfferId) {
                        // Isolated sessions: one or both have superOfferId, do not merge!
                        continue;
                    }
                    if (pkg && app.packageName && app.packageName.toLowerCase() === pkg.toLowerCase()) {
                        targetKey = key;
                        break;
                    }
                    if (h.appName && app.appName && app.appName.toLowerCase() === h.appName.toLowerCase()) {
                        targetKey = key;
                        break;
                    }
                }
            }
            const groupKey = targetKey || soId || pkg;
            if (!appMap.has(groupKey)) {
                const isVerif = h.isVerificationEnabled === true;
                appMap.set(groupKey, {
                    superOfferId: soId,
                    packageName: pkg,
                    appName: h.appName || pkg,
                    isVerificationEnabled: isVerif,
                    configSnapshot: h.configSnapshot || null,
                    method: Number(h.method || h.activeMethod) || (h.configSnapshot?.activeMethod ? Number(h.configSnapshot.activeMethod) : null),
                    status: h.status || 'in_progress',
                    totalCoinsEarned: 0,
                    totalOfferCoins: 0,
                    createdAt: h.createdAt,
                    lastActivityAt: h.removedAt || h.completedAt || h.createdAt,
                    steps: {
                        install: { stepName: 'Install App & Initial Launch', status: 'not_done', coins: 0, completedAt: null },
                        screenshot: { stepName: 'Screenshot Proof', status: 'not_submitted', coins: 0, imageUrl: '', rejectionReason: '', createdAt: null },
                        usageSteps: []
                    }
                });
            }

            const app = appMap.get(groupKey);
            if (!app.superOfferId && soId) {
                app.superOfferId = soId;
            }
            if (h.status === 'removed' || h.status === 'uninstalled' || h.status === 'deducted' || h.stepType === 'uninstalled' || h.stepType === 'removed' || h.stepType === 'deduction') {
                app.status = (h.status === 'uninstalled' || h.stepType === 'uninstalled') ? 'uninstalled' : 'removed';
                app.lastActivityAt = h.removedAt || h.createdAt || app.lastActivityAt;
            }
            if (h.configSnapshot && !app.configSnapshot) {
                app.configSnapshot = h.configSnapshot;
            }
            if ((h.method || h.activeMethod) && !app.method) {
                app.method = Number(h.method || h.activeMethod);
            }
            if (h.isVerificationEnabled !== undefined) {
                app.isVerificationEnabled = h.isVerificationEnabled === true;
            }

            if (h.stepType === 'install' || h.stepType === 'ad' || (h.stepNumber === 1 && h.stepType !== 'usage' && h.stepType !== 'daily_usage' && h.stepType !== 'screenshot')) {
                if (h.status === 'completed' || h.status === 'approved' || Number(h.coins) > 0) {
                    app.steps.install.status = 'completed';
                    app.steps.install.coins = Math.max(Number(app.steps.install.coins) || 0, Number(h.coins) || 0);
                    app.steps.install.completedAt = h.completedAt || h.createdAt || app.steps.install.completedAt;
                } else if (app.steps.install.status !== 'completed') {
                    app.steps.install.status = h.status || 'in_progress';
                }
            } else if (h.stepType === 'usage' || h.stepType === 'daily_usage') {
                // usage steps tracked
            }
        });

        // Also ensure all apps from ScreenshotProof collection are initialized in appMap
        proofs.forEach(p => {
            const rawOfferId = (p.offerId || '').trim();
            const pkgFromOffer = rawOfferId ? rawOfferId.replace('super_offer_', '') : '';
            const pkg = (p.packageName || pkgFromOffer || p.appName || 'super_offer_app').trim();
            const soId = (p.superOfferId && p.superOfferId !== 'undefined' ? p.superOfferId : '').trim();

            let targetGroupKey = soId;
            if (!targetGroupKey || !appMap.has(targetGroupKey)) {
                for (const [key, app] of appMap.entries()) {
                    if (soId && app.superOfferId === soId) {
                        targetGroupKey = key;
                        break;
                    }
                    if (!soId && (app.packageName === pkg || app.appName === p.appName)) {
                        targetGroupKey = key;
                        break;
                    }
                }
            }
            if (!targetGroupKey) targetGroupKey = soId || pkg;

            if (!appMap.has(targetGroupKey)) {
                appMap.set(targetGroupKey, {
                    superOfferId: soId,
                    packageName: pkg,
                    appName: p.appName || pkg,
                    isVerificationEnabled: true,
                    configSnapshot: null,
                    method: 4,
                    status: 'in_progress',
                    totalCoinsEarned: 0,
                    totalOfferCoins: 0,
                    createdAt: p.createdAt,
                    lastActivityAt: p.createdAt,
                    steps: {
                        install: { stepName: 'Install App & Initial Launch', status: 'completed', coins: 0, completedAt: p.createdAt },
                        screenshot: { stepName: 'Screenshot Proof', status: 'not_submitted', coins: 0, imageUrl: '', rejectionReason: '', createdAt: null },
                        usageSteps: []
                    }
                });
            }
        });

        // Resolve Screenshot Proof step accurately for each app (prevent older rejected proof from overwriting approved status!)
        appMap.forEach(app => {
            const pkg = app.packageName;
            const appSoId = (app.superOfferId || '').trim();
            const appTime = new Date(app.createdAt || app.lastActivityAt || 0).getTime();

            const appProofs = proofs.filter(p => {
                const pSoId = (p.superOfferId && p.superOfferId !== 'undefined' ? p.superOfferId : '').trim();
                if (appSoId && pSoId) {
                    return pSoId === appSoId;
                }
                if (appSoId || pSoId) return false;
                const matchesPkg = Boolean(
                    (p.offerId && (p.offerId === ('super_offer_' + pkg) || p.offerId.replace('super_offer_', '') === pkg)) ||
                    p.appName === app.appName ||
                    p.appName === pkg ||
                    p.packageName === pkg
                );
                return matchesPkg;
            });

            const appHistory = history.filter(h => {
                const hSoId = (h.superOfferId || '').trim();
                if (appSoId && hSoId) {
                    return hSoId === appSoId;
                }
                if (appSoId || hSoId) return false;
                const hPkg = (h.packageName || '').trim().toLowerCase();
                const aPkg = (pkg || '').trim().toLowerCase();
                const hName = (h.appName || '').trim().toLowerCase();
                const aName = (app.appName || '').trim().toLowerCase();
                return (hPkg && aPkg && hPkg === aPkg) || (hName && aName && hName === aName);
            });

            // Check if screenshot was approved or completed
            const hasApprovedProof = appProofs.some(p => p.status === 'approved' || p.status === 'completed');
            const hasApprovedHistory = appHistory.some(h => h.stepType === 'screenshot' && (h.status === 'approved' || h.status === 'completed'));
            const hasUsageDone = appHistory.some(h => (h.stepType === 'usage' || h.stepType === 'daily_usage' || h.stepNumber >= 3) && (h.status === 'completed' || h.status === 'approved'));

            const isScreenshotApproved = hasApprovedProof || hasApprovedHistory || hasUsageDone;

            if (isScreenshotApproved) {
                app.steps.screenshot.status = 'approved';
                app.steps.screenshot.rejectionReason = '';
                const approvedProof = appProofs.find(p => p.status === 'approved' || p.status === 'completed') || appProofs[0];
                const approvedHistory = appHistory.find(h => h.stepType === 'screenshot' && (h.status === 'approved' || h.status === 'completed'));
                const scCoins = Number(approvedProof?.coins) || Number(approvedHistory?.coins) || Number(app.configSnapshot?.screenshotCoins) || Number(superOfferConfig?.screenshotCoins) || 200;
                app.steps.screenshot.coins = scCoins;
                let img = approvedProof?.imageUrl || approvedProof?.proofImageUrl || approvedHistory?.proofImageUrl || (appProofs[0] ? (appProofs[0].imageUrl || appProofs[0].proofImageUrl) : '');
                if (img && !img.startsWith('http') && !img.startsWith('/') && !img.startsWith('data:')) img = '/' + img;
                app.steps.screenshot.imageUrl = img || '';
                app.steps.screenshot.proofId = approvedProof?._id ? String(approvedProof._id) : (approvedHistory?._id ? String(approvedHistory._id) : '');
                app.steps.screenshot.completedAt = approvedProof?.reviewedAt || approvedProof?.updatedAt || approvedHistory?.completedAt || approvedHistory?.createdAt || null;
                app.steps.screenshot.submittedAt = approvedProof?.createdAt || approvedHistory?.createdAt || null;
                app.steps.screenshot.reviewedAt = approvedProof?.reviewedAt || approvedHistory?.reviewedAt || null;
            } else if (appProofs.length > 0) {
                // Latest proof dictates current state (since appProofs is sorted newest first)
                const latestProof = appProofs[0];
                let img = latestProof.imageUrl || latestProof.proofImageUrl || '';
                if (img && !img.startsWith('http') && !img.startsWith('/') && !img.startsWith('data:')) img = '/' + img;
                app.steps.screenshot.imageUrl = img;
                app.steps.screenshot.proofId = latestProof?._id ? String(latestProof._id) : '';
                app.steps.screenshot.submittedAt = latestProof?.createdAt || null;
                app.steps.screenshot.reviewedAt = latestProof?.reviewedAt || latestProof?.updatedAt || null;
                app.steps.screenshot.completedAt = latestProof?.reviewedAt || null;
                if (latestProof.status === 'pending') {
                    app.steps.screenshot.status = 'pending_proof';
                    app.steps.screenshot.rejectionReason = '';
                    app.steps.screenshot.coins = Number(latestProof.coins) || Number(app.configSnapshot?.screenshotCoins) || Number(superOfferConfig?.screenshotCoins) || 0;
                } else if (latestProof.status === 'rejected') {
                    app.steps.screenshot.status = 'rejected';
                    app.steps.screenshot.rejectionReason = sanitizeSoRejectionReason(latestProof.rejectionReason);
                    app.steps.screenshot.coins = 0;
                } else {
                    app.steps.screenshot.status = latestProof.status;
                    app.steps.screenshot.rejectionReason = '';
                    app.steps.screenshot.coins = Number(latestProof.coins) || 0;
                }
            } else {
                const latestScHistory = appHistory.find(h => h.stepType === 'screenshot');
                if (latestScHistory) {
                    let img = latestScHistory.proofImageUrl || '';
                    if (img && !img.startsWith('http') && !img.startsWith('/') && !img.startsWith('data:')) img = '/' + img;
                    app.steps.screenshot.imageUrl = img;
                    app.steps.screenshot.proofId = latestScHistory?._id ? String(latestScHistory._id) : '';
                    app.steps.screenshot.submittedAt = latestScHistory?.createdAt || null;
                    app.steps.screenshot.reviewedAt = latestScHistory?.reviewedAt || latestScHistory?.updatedAt || null;
                    app.steps.screenshot.completedAt = latestScHistory?.completedAt || null;
                    if (latestScHistory.status === 'pending') {
                        app.steps.screenshot.status = 'pending_proof';
                        app.steps.screenshot.rejectionReason = '';
                        app.steps.screenshot.coins = Number(latestScHistory.coins) || 0;
                    } else if (latestScHistory.status === 'rejected') {
                        app.steps.screenshot.status = 'rejected';
                        app.steps.screenshot.rejectionReason = sanitizeSoRejectionReason(latestScHistory.rejectionReason);
                        app.steps.screenshot.coins = 0;
                    } else {
                        app.steps.screenshot.status = latestScHistory.status;
                        app.steps.screenshot.rejectionReason = '';
                        app.steps.screenshot.coins = Number(latestScHistory.coins) || 0;
                    }
                } else {
                    app.steps.screenshot.status = (app.steps.install && app.steps.install.status === 'completed') ? 'pending_upload' : 'not_submitted';
                    app.steps.screenshot.rejectionReason = '';
                }
            }
        });

        // Determine Overall App Status & calculate total potential offer coins & distribute into completedApps vs pendingApps vs removedApps vs uninstalledApps
        Array.from(appMap.values()).forEach(app => {
            const isInstallDone = app.steps.install && app.steps.install.status === 'completed';
            const scStatus = app.steps.screenshot ? app.steps.screenshot.status : 'not_submitted';

            const aSoId = (app.superOfferId || '').trim();
            const appHistory = history.filter(h => {
                const hSoId = (h.superOfferId || '').trim();
                if (aSoId && hSoId) {
                    return aSoId === hSoId;
                }
                if (aSoId || hSoId) {
                    return false;
                }
                const hPkg = (h.packageName || '').trim().toLowerCase();
                const aPkg = (app.packageName || '').trim().toLowerCase();
                const hName = (h.appName || '').trim().toLowerCase();
                const aName = (app.appName || '').trim().toLowerCase();
                return (hPkg && aPkg && hPkg === aPkg) || (hName && aName && hName === aName);
            });

            const appProofs = proofs.filter(p => {
                const pSoId = (p.superOfferId && p.superOfferId !== 'undefined' ? p.superOfferId : '').trim();
                if (aSoId && pSoId) {
                    return pSoId === aSoId;
                }
                if (aSoId || pSoId) {
                    return false;
                }
                const pkg = (app.packageName || '').trim().toLowerCase();
                const matchesPkg = Boolean(
                    (p.offerId && (p.offerId === ('super_offer_' + pkg) || p.offerId.replace('super_offer_', '') === pkg)) ||
                    (p.appName && app.appName && p.appName.trim().toLowerCase() === app.appName.trim().toLowerCase()) ||
                    (p.packageName && pkg && p.packageName.trim().toLowerCase() === pkg)
                );
                return matchesPkg;
            });

            const activeMethod = Number(app.method || app.configSnapshot?.activeMethod || superOfferConfig?.activeMethod || 4);
            app.method = activeMethod;

            const isMultiStepMethod = (activeMethod === 3 || activeMethod === 4);
            app.isVerificationEnabled = isMultiStepMethod && (app.isVerificationEnabled !== false);

            const isScreenshotOn = app.isVerificationEnabled && (activeMethod === 4) &&
                (app.configSnapshot?.screenshotVerificationEnabled !== false && superOfferConfig?.screenshotVerificationEnabled !== false);

            const fallbackUsageSteps = [
                { stepNumber: 1, name: 'Use App Step 1', minutes: 5, usageSeconds: 300, coins: 500, cooldownSeconds: 0, hoursGap: 0 },
                { stepNumber: 2, name: 'Use App Step 2', minutes: 5, usageSeconds: 300, coins: 500, cooldownSeconds: 86400, hoursGap: 86400 },
                { stepNumber: 3, name: 'Use App Step 3', minutes: 5, usageSeconds: 300, coins: 500, cooldownSeconds: 86400, hoursGap: 86400 }
            ];

            let configuredUsageSteps = [];
            if (isMultiStepMethod) {
                if (activeMethod === 4) {
                    configuredUsageSteps = (app.configSnapshot && Array.isArray(app.configSnapshot.usageStepsM4) && app.configSnapshot.usageStepsM4.length > 0)
                        ? app.configSnapshot.usageStepsM4
                        : ((app.configSnapshot && Array.isArray(app.configSnapshot.usageSteps) && app.configSnapshot.usageSteps.length > 0)
                            ? app.configSnapshot.usageSteps
                            : ((superOfferConfig && Array.isArray(superOfferConfig.usageStepsM4) && superOfferConfig.usageStepsM4.length > 0)
                                ? superOfferConfig.usageStepsM4
                                : ((superOfferConfig && Array.isArray(superOfferConfig.usageSteps) && superOfferConfig.usageSteps.length > 0)
                                    ? superOfferConfig.usageSteps
                                    : fallbackUsageSteps)));
                } else {
                    configuredUsageSteps = (app.configSnapshot && Array.isArray(app.configSnapshot.usageStepsM3) && app.configSnapshot.usageStepsM3.length > 0)
                        ? app.configSnapshot.usageStepsM3
                        : ((app.configSnapshot && Array.isArray(app.configSnapshot.usageSteps) && app.configSnapshot.usageSteps.length > 0)
                            ? app.configSnapshot.usageSteps
                            : ((superOfferConfig && Array.isArray(superOfferConfig.usageStepsM3) && superOfferConfig.usageStepsM3.length > 0)
                                ? superOfferConfig.usageStepsM3
                                : ((superOfferConfig && Array.isArray(superOfferConfig.usageSteps) && superOfferConfig.usageSteps.length > 0)
                                    ? superOfferConfig.usageSteps
                                    : fallbackUsageSteps)));
                }
            }
            const hasUsageSteps = configuredUsageSteps.length > 0;

            const installCoins = (app.steps?.install?.coins > 0)
                ? Number(app.steps.install.coins)
                : (Number(app.configSnapshot?.reward) || Number(superOfferConfig?.reward) || 0);

            const screenshotCoins = isScreenshotOn
                ? (Number(app.steps?.screenshot?.coins) || Number(app.configSnapshot?.screenshotCoins) || Number(superOfferConfig?.screenshotCoins) || 0)
                : 0;

            let usageCoinsTotal = 0;
            if (isMultiStepMethod && hasUsageSteps) {
                configuredUsageSteps.forEach(st => {
                    usageCoinsTotal += (Number(st.coins) || 0);
                });
            }

            app.totalOfferCoins = isMultiStepMethod ? (installCoins + screenshotCoins + usageCoinsTotal) : installCoins;

            app.steps.usageSteps = configuredUsageSteps.map((st, i) => {
                const stepNum = isScreenshotOn ? (i + 3) : (i + 2);
                const stepHistory = appHistory.find(h => {
                    if (h.stepNumber === stepNum || (h.stepType === 'usage' && h.stepNumber === (i + 1))) return true;
                    if (h.stepType === 'usage' && h.stepName && st.name && h.stepName.trim().toLowerCase() === st.name.trim().toLowerCase()) {
                        return true;
                    }
                    return false;
                });
                const stIsDone = Boolean(st.completed === true || st.isCompleted === true) || Boolean(stepHistory && (stepHistory.status === 'completed' || stepHistory.status === 'approved'));
                const stIsSkipped = st.status === 'skipped' || Boolean(stepHistory && stepHistory.status === 'skipped');
                const stIsInProgress = !stIsDone && !stIsSkipped && Boolean(
                    st.readyToClaim === true ||
                    st.adminStatus === 'in_progress' ||
                    st.status === 'in_progress' ||
                    (stepHistory && stepHistory.status === 'in_progress')
                );
                const resolvedStepStatus = stIsDone ? 'completed' : (stIsSkipped ? 'skipped' : (stIsInProgress ? 'in_progress' : 'pending'));
                const rawCdVal = (st.cooldownSeconds !== undefined && st.cooldownSeconds !== null && st.cooldownSeconds !== '')
                    ? Number(st.cooldownSeconds)
                    : (Number(st.hoursGap) > 100 ? Number(st.hoursGap) : ((Number(st.hoursGap) || 0) * 3600));
                const cdSecVal = Math.max(0, rawCdVal || 0);
                const effUsageSec = Number(st.targetUsageSeconds) > 0 ? Number(st.targetUsageSeconds) : (Number(st.usageSeconds) > 0 ? Number(st.usageSeconds) : 300);

                return {
                    stepNumber: stepNum,
                    name: st.name || `Use App Step ${i + 1}`,
                    minutes: st.minutes || Math.round(effUsageSec / 60),
                    usageSeconds: effUsageSec,
                    coins: Number(st.coins) || 0,
                    cooldownSeconds: cdSecVal,
                    hoursGap: cdSecVal,
                    readyToClaim: Boolean(st.readyToClaim === true || st.adminStatus === 'in_progress'),
                    status: resolvedStepStatus,
                    completedAt: stIsDone ? (stepHistory ? (stepHistory.completedAt || stepHistory.createdAt) : (st.completedAt || null)) : null
                };
            });

            // Accurately calculate earnedCoins strictly from verified completed unique steps (prevents double-counting from multiple test runs)
            let earnedCoins = (isInstallDone ? installCoins : 0);
            if (isScreenshotOn && (scStatus === 'approved' || scStatus === 'completed')) {
                earnedCoins += (Number(app.steps?.screenshot?.coins) || screenshotCoins);
            }
            if (isMultiStepMethod && Array.isArray(app.steps.usageSteps)) {
                app.steps.usageSteps.forEach(st => {
                    if (st.status === 'completed' || st.status === 'approved') {
                        earnedCoins += (Number(st.coins) || 0);
                    }
                });
            }

            // Also check appHistory for all unique positive step coins earned during this offer attempt (even if subsequently uninstalled/removed)
            // Check if this specific app had an approved & rewarded screenshot proof
            const hasRewardedProof = rewardedProofs.some(r => {
                const rSoId = (r.superOfferId || r.offerId || '').trim();
                if (aSoId && rSoId) return aSoId === rSoId;
                if (aSoId || rSoId) return false;
                const rPkg = (r.packageName || r.appName || '').trim().toLowerCase();
                const aPkg = (app.packageName || '').trim().toLowerCase();
                const aName = (app.appName || '').trim().toLowerCase();
                return (aPkg && rPkg && aPkg === rPkg) || (aName && rPkg && aName === rPkg);
            });

            const hasApprovedProof = appProofs.some(p => p.status === 'approved' || p.status === 'completed');

            // Also check appHistory for all unique positive step coins earned during this offer attempt (even if subsequently uninstalled/removed)
            const earnedHistStepMap = new Map();
            for (const h of appHistory) {
                if (h.stepType !== 'deduction' && h.stepType !== 'removed' && h.stepType !== 'uninstalled' && Number(h.coins) > 0) {
                    // Screenshot step must only be counted if it was approved or rewarded! Never count pending/rejected screenshot
                    if (h.stepType === 'screenshot') {
                        const isScApproved = (h.status === 'approved' || h.status === 'completed' || hasRewardedProof || hasApprovedProof);
                        if (!isScApproved) continue;
                    }
                    if (h.stepType === 'usage' || h.stepType === 'daily_usage') {
                        const isUsageDone = (h.status === 'completed' || h.status === 'approved' || h.completedAt);
                        if (!isUsageDone) continue;
                    }

                    const key = `${h.stepType}_${h.stepNumber || 0}`;
                    if (!earnedHistStepMap.has(key)) {
                        earnedHistStepMap.set(key, Number(h.coins) || 0);
                    }
                }
            }
            let histEarnedTotal = 0;
            for (const c of earnedHistStepMap.values()) {
                histEarnedTotal += c;
            }

            // If proof exists and was approved or rewarded, and screenshot step was not already counted
            const hasScreenshotInHist = Array.from(earnedHistStepMap.keys()).some(k => k.startsWith('screenshot'));
            const approvedProof = appProofs.find(p => p.status === 'approved' || p.status === 'completed');
            if ((approvedProof || hasRewardedProof) && !hasScreenshotInHist) {
                const scCoins = Number(approvedProof?.coins) || Number(app.steps?.screenshot?.coins) || 150;
                histEarnedTotal += scCoins;
            }

            app.totalCoinsEarned = Math.min(Math.max(earnedCoins, histEarnedTotal), app.totalOfferCoins);

            const appTime = app.createdAt ? new Date(app.createdAt).getTime() : 0;
            const isPackageUninstalled = history.some(h => {
                const isUninstStatus = (h.status === 'uninstalled' || h.stepType === 'uninstalled');
                if (!isUninstStatus) return false;

                const appSoId = (app.superOfferId || '').trim();
                const hSoId = (h.superOfferId || '').trim();
                if (appSoId && hSoId) return appSoId === hSoId;
                if (appSoId || hSoId) return false;

                const hPkg = (h.packageName || '').trim().toLowerCase();
                const aPkg = (app.packageName || '').trim().toLowerCase();
                const hName = (h.appName || '').trim().toLowerCase();
                const aName = (app.appName || '').trim().toLowerCase();
                const matches = (hPkg && aPkg && hPkg === aPkg) || (hName && aName && hName === aName);
                if (!matches) return false;

                const hTime = h.createdAt ? new Date(h.createdAt).getTime() : 0;
                return appTime > 0 && hTime > (appTime + 5000);
            });
            const isPackageRemoved = history.some(h => {
                const isRemStatus = (h.status === 'removed' || h.stepType === 'removed' || h.status === 'deducted' || h.stepType === 'deduction');
                if (!isRemStatus) return false;

                const appSoId = (app.superOfferId || '').trim();
                const hSoId = (h.superOfferId || '').trim();
                if (appSoId && hSoId) return appSoId === hSoId;
                if (appSoId || hSoId) {
                    const hPkg = (h.packageName || '').trim().toLowerCase();
                    const aPkg = (app.packageName || '').trim().toLowerCase();
                    if (hPkg && aPkg && hPkg === aPkg) return true;
                    return false;
                }

                const hPkg = (h.packageName || '').trim().toLowerCase();
                const aPkg = (app.packageName || '').trim().toLowerCase();
                const hName = (h.appName || '').trim().toLowerCase();
                const aName = (app.appName || '').trim().toLowerCase();
                const matches = (hPkg && aPkg && hPkg === aPkg) || (hName && aName && hName === aName);
                if (!matches) return false;

                const hTime = h.createdAt ? new Date(h.createdAt).getTime() : 0;
                return appTime > 0 && hTime > (appTime + 5000);
            });

            // CASE 0B: Uninstalled offers - SEPARATE LIST!
            if (app.status === 'uninstalled' || isPackageUninstalled) {
                app.status = 'uninstalled';
                if (app.totalCoinsEarned <= 0) {
                    app.totalCoinsEarned = installCoins || Number(app.configSnapshot?.reward) || 201;
                }
                if (!uninstalledApps.some(u => (u.packageName && u.packageName === app.packageName) || (u.superOfferId && app.superOfferId && u.superOfferId === app.superOfferId))) {
                    uninstalledApps.push(app);
                }
                return;
            }

            // CASE 0A: Removed offers - SEPARATE LIST!
            if (app.status === 'removed' || isPackageRemoved) {
                app.status = 'removed';
                if (!removedApps.some(u => (u.packageName && u.packageName === app.packageName) || (u.superOfferId && u.superOfferId === app.superOfferId))) {
                    removedApps.push(app);
                }
                return;
            }

            // CASE 1: Single-Step Tasks (Method 1 or Method 2, or verification OFF)
            if (!isMultiStepMethod || !app.isVerificationEnabled) {
                if (isInstallDone) {
                    app.status = 'completed';
                    app.totalCoinsEarned = app.totalOfferCoins;
                    completedApps.push(app);
                } else {
                    app.status = 'in_progress';
                    pendingApps.push(app);
                }
                return;
            }

            // CASE 2: Multi-Step Pipeline (Method 3 or Method 4)
            let allUsageStepsDone = true;
            if (hasUsageSteps) {
                for (let i = 0; i < configuredUsageSteps.length; i++) {
                    const stepNum = isScreenshotOn ? (i + 3) : (i + 2);
                    const st = configuredUsageSteps[i];
                    const isDone = Boolean(st && (st.completed === true || st.isCompleted === true || st.status === 'skipped')) || appHistory.some(h => {
                        const isStatusDone = (h.status === 'completed' || h.status === 'approved' || h.status === 'skipped');
                        if (!isStatusDone) return false;
                        if (h.stepNumber === stepNum || (h.stepType === 'usage' && h.stepNumber === (i + 1))) return true;
                        if (h.stepType === 'usage' && h.stepName && st.name && h.stepName.trim().toLowerCase() === st.name.trim().toLowerCase()) {
                            return true;
                        }
                        return false;
                    });
                    if (!isDone) {
                        allUsageStepsDone = false;
                        break;
                    }
                }
            }

            const isScreenshotBypassed = !isScreenshotOn;

            if (isScreenshotBypassed || scStatus === 'approved' || scStatus === 'completed') {
                if (hasUsageSteps && !allUsageStepsDone) {
                    app.status = 'in_progress';
                    if (app.totalCoinsEarned >= app.totalOfferCoins) {
                        app.totalCoinsEarned = earnedCoins;
                    }
                    pendingApps.push(app);
                } else {
                    app.status = 'completed';
                    app.totalCoinsEarned = app.totalOfferCoins;
                    completedApps.push(app);
                }
            } else if (scStatus === 'rejected') {
                app.status = 'rejected';
                pendingApps.push(app);
            } else if (scStatus === 'pending_proof' || scStatus === 'pending') {
                app.status = 'pending_proof';
                pendingApps.push(app);
            } else {
                app.status = isInstallDone ? 'pending_upload' : 'in_progress';
                pendingApps.push(app);
            }
        });

        completedApps.sort((a, b) => new Date(b.lastActivityAt || 0) - new Date(a.lastActivityAt || 0));
        pendingApps.sort((a, b) => new Date(b.lastActivityAt || 0) - new Date(a.lastActivityAt || 0));
        removedApps.sort((a, b) => new Date(b.lastActivityAt || 0) - new Date(a.lastActivityAt || 0));
        uninstalledApps.sort((a, b) => new Date(b.lastActivityAt || 0) - new Date(a.lastActivityAt || 0));

        // 6. Enrich and sort combined history chronologically descending
        history.forEach(h => {
            let m = Number(h.activeMethod || h.method);
            if (!m) {
                if (h.configSnapshot && h.configSnapshot.activeMethod) {
                    m = Number(h.configSnapshot.activeMethod);
                } else if (h.stepType === 'screenshot' || h.proofImageUrl) {
                    m = 4;
                } else if (h.stepType === 'usage' && (h.configSnapshot?.screenshotVerificationEnabled === false || superOfferConfig?.screenshotVerificationEnabled === false)) {
                    m = 3;
                } else if (h.isVerificationEnabled === false || superOfferConfig?.superOfferVerificationEnabled === false) {
                    m = (superOfferConfig?.installTask === false) ? 1 : 2;
                } else {
                    m = Number(superOfferConfig?.activeMethod) || 4;
                }
            }
            h.method = m;
        });
        history.sort((a, b) => new Date(b.createdAt || 0) - new Date(a.createdAt || 0));

        // 7. Apply status filtering
        if (status && status !== 'all') {
            history = history.filter(h => {
                if (status === 'pending_proof' || status === 'pending') {
                    return h.status === 'pending_proof' || h.status === 'pending' || h.status === 'started';
                }
                return h.status === status;
            });
        }

        // 8. Calculate KPI summary
        const totalCoins = Array.from(appMap.values()).reduce((sum, h) => sum + (Number(h.totalCoinsEarned) || 0), 0);
        const summary = {
            totalStarted: completedApps.length + pendingApps.length + removedApps.length + uninstalledApps.length,
            totalCompleted: completedApps.length,
            totalPending: pendingApps.length,
            totalRemoved: removedApps.length,
            totalUninstalled: uninstalledApps.length,
            totalCoinsEarned: totalCoins,
        };

        const effGapMinutes = Number(userDoc?.superOfferGapMinutes !== undefined && userDoc?.superOfferGapMinutes !== null ? userDoc.superOfferGapMinutes : (superOfferConfig?.gapMinutes || superOfferConfig?.hoursGap || 60));
        let effectiveLastClaim = userDoc?.lastSuperOfferClaim || null;
        if (effectiveLastClaim && userDoc?.superOfferCooldownResetAt && new Date(effectiveLastClaim) < new Date(userDoc.superOfferCooldownResetAt)) {
            effectiveLastClaim = null;
        }

        if (!effectiveLastClaim) {
            const uidList = [String(targetUserId).trim()];
            if (userDoc?.userId) uidList.push(String(userDoc.userId).trim());
            if (userDoc?.email) uidList.push(String(userDoc.email).trim());
            if (userDoc?.gmail) uidList.push(String(userDoc.gmail).trim());
            if (userDoc?.firebaseUid) uidList.push(String(userDoc.firebaseUid).trim());

            const resetTime = userDoc?.superOfferCooldownResetAt ? new Date(userDoc.superOfferCooldownResetAt).getTime() : 0;
            const recentClaim = await RewardHistory.findOne({
                userId: { $in: Array.from(new Set(uidList)) },
                $or: [
                    { provider: { $in: ['Super Offer Task', 'Super Offer', 'Super Offer Proof'] } },
                    { provider: 'Super Offer Step 1', offerId: { $ne: 'm4_step1' } }
                ]
            }).sort({ createdAt: -1 }).lean();

            if (recentClaim && new Date(recentClaim.createdAt).getTime() > resetTime) {
                effectiveLastClaim = recentClaim.createdAt;
            }
        }

        const conversionRate = Number(appDataDoc?.config?.conversionRate) > 0
            ? Number(appDataDoc.config.conversionRate)
            : 150;

        return res.json({
            success: true,
            conversionRate,
            superOfferConfig: superOfferConfig || {},
            userActiveSnapshot: await snapshotService.getActiveSnapshot(String(userDoc?.userId || uidList[0] || '')) || null,
            apps: [...completedApps, ...pendingApps, ...removedApps, ...uninstalledApps],
            pendingApps,
            completedApps,
            removedApps,
            uninstalledApps,
            history,
            summary,
            cooldownInfo: {
                gapMinutes: effGapMinutes,
                lastClaim: effectiveLastClaim,
                isUnlocked: Boolean(userDoc?.isSuperOfferUnlocked)
            }
        });
    } catch (err) {
        console.error('🔥 Error fetching user super offer history:', err);
        return res.status(500).json({ success: false, message: 'Server error' });
    }
});

// DELETE SINGLE SUPER OFFER HISTORY ITEM
router.post('/admin/user-super-offer-history/delete/:id', adminAuth, async (req, res) => {
    try {
        await connectMongo();
        const id = req.params.id;

        let hRes = null;
        let pRes = null;
        if (id && id.match(/^[0-9a-fA-F]{24}$/)) {
            hRes = await SuperOfferHistory.findByIdAndDelete(id);
            pRes = await ScreenshotProof.findByIdAndDelete(id);
        }

        if (hRes || pRes) {
            return res.json({ success: true, message: 'Super Offer history item deleted successfully' });
        }
        return res.status(404).json({ success: false, message: 'Record not found' });
    } catch (err) {
        console.error('🔥 Error deleting super offer history item:', err);
        return res.status(500).json({ success: false, message: 'Server error' });
    }
});

// DELETE ENTIRE APP SUPER OFFER RECORD FOR A USER
router.post('/admin/user-super-offer-history/delete-app', adminAuth, async (req, res) => {
    try {
        await connectMongo();
        const { userId, packageName, superOfferId } = req.body || {};
        if (!userId || (!packageName && !superOfferId)) {
            return res.status(400).json({ success: false, message: 'Missing userId or packageName' });
        }

        const userDoc = await User.findOne({
            $or: [
                { userId: userId },
                { userId: String(userId).trim() },
                { email: userId },
                { gmail: userId }
            ]
        }).lean();

        const uidList = [userId, String(userId).trim()];
        if (userDoc) {
            if (userDoc.userId) {
                uidList.push(userDoc.userId);
                uidList.push(String(userDoc.userId).trim());
            }
            if (userDoc.email) uidList.push(userDoc.email);
            if (userDoc.gmail) uidList.push(userDoc.gmail);
        }

        const pkgRegex = new RegExp('^' + String(packageName || '').replace(/[-\/\\^$*+?.()|[\]{}]/g, '\\$&') + '$', 'i');
        const offerIdRegex = new RegExp(String(packageName || '').replace(/[-\/\\^$*+?.()|[\]{}]/g, '\\$&'), 'i');

        const userFilter = {
            $or: [
                { userId: { $in: uidList } },
                { userEmail: { $in: uidList } }
            ]
        };

        const superOfferFilter = {
            $and: [
                userFilter
            ]
        };

        if (superOfferId) {
            superOfferFilter.$and.push({ superOfferId });
        } else {
            superOfferFilter.$and.push({
                $or: [
                    { packageName: pkgRegex },
                    { appName: pkgRegex },
                    { offerId: offerIdRegex }
                ]
            });
        }

        const proofFilter = {
            $and: [
                userFilter
            ]
        };

        if (superOfferId) {
            proofFilter.$and.push({
                $or: [
                    { superOfferId },
                    { offerId: offerIdRegex }
                ]
            });
        } else {
            proofFilter.$and.push({
                $or: [
                    { offerId: offerIdRegex },
                    { appName: pkgRegex }
                ]
            });
        }

        // If removeCoinDeductionEnabled is ON, deduct collected coins from user wallet
        let deductResult = { deducted: false, coins: 0 };
        try {
            const { deductCoinsForRemovedSuperOffer } = require('../services/superOfferDeductionService');
            deductResult = await deductCoinsForRemovedSuperOffer(userId, packageName, req.body?.appName, 'removed', superOfferId);
        } catch (deductErr) {
            console.error('⚠️ Error in deductCoinsForRemovedSuperOffer in delete-app:', deductErr.message);
        }

        // Permanently clear/delete from SuperOfferHistory and ScreenshotProof so offer is cleared from table
        const hRes = await SuperOfferHistory.deleteMany(superOfferFilter);
        const pRes = await ScreenshotProof.deleteMany(proofFilter);

        // Check if any active/pending super offers remain
        const remainingPendingCount = await SuperOfferHistory.countDocuments({
            ...userFilter,
            status: { $in: ['started', 'in_progress', 'pending', 'pending_proof', 'pending_upload'] }
        });

        const activeSnapForUser = await snapshotService.getActiveSnapshot(String(userDoc?.userId || uidList[0] || ''));
        if (remainingPendingCount === 0 || activeSnapForUser?.packageName === packageName) {
            await User.updateMany(
                {
                    $or: [
                        { userId: { $in: uidList } },
                        { email: { $in: uidList } },
                        { gmail: { $in: uidList } }
                    ]
                },
                {
                    $set: {
                        isSuperOfferUnlocked: false,
                        superOfferUnlockedAt: null,
                        superOfferUnlockedMethod: null
                    }
                }
            ).catch(() => { });
            await snapshotService.closeActiveForUsers(uidList, 'removed').catch(() => { });
        }

        // Invalidate Redis cache for all userId variations
        try {
            const cacheService = require('../../services/cacheService');
            if (cacheService && cacheService.del) {
                for (const u of uidList) {
                    await cacheService.del('so_user_' + u);
                    await cacheService.del('user_data_' + u);
                }
            }
        } catch (_) { }

        const responseMsg = deductResult.deducted
            ? `Successfully cleared offer for ${packageName} and deducted ${deductResult.coins} coins.`
            : `Successfully cleared offer for ${packageName}`;

        return res.json({
            success: true,
            message: responseMsg,
            deducted: deductResult.deducted,
            coinsDeducted: deductResult.coins,
            modifiedCount: (hRes.deletedCount || 0) + (pRes.deletedCount || 0)
        });
    } catch (err) {
        console.error('🔥 Error deleting super offer app history:', err);
        return res.status(500).json({ success: false, message: 'Server error' });
    }
});

// BULK CLEAR SUPER OFFER RECORDS FOR A USER (PENDING, COMPLETED, TIMELINE, ALL)
router.post('/admin/user-super-offer-history/clear', adminAuth, async (req, res) => {
    try {
        await connectMongo();
        const { userId, category, packageNames } = req.body || {};
        if (!userId) {
            return res.status(400).json({ success: false, message: 'Missing userId' });
        }

        const userDoc = await User.findOne({
            $or: [
                { userId: userId },
                { userId: String(userId).trim() },
                { email: userId },
                { gmail: userId }
            ]
        }).lean();

        const uidList = [userId, String(userId).trim()];
        if (userDoc) {
            if (userDoc.userId) {
                uidList.push(userDoc.userId);
                uidList.push(String(userDoc.userId).trim());
            }
            if (userDoc.email) uidList.push(userDoc.email);
            if (userDoc.gmail) uidList.push(userDoc.gmail);
        }

        const userFilter = {
            $or: [
                { userId: { $in: uidList } },
                { userEmail: { $in: uidList } }
            ]
        };

        const { deductCoinsForRemovedSuperOffer } = require('../services/superOfferDeductionService');
        let totalCoinsDeducted = 0;
        let deletedCount = 0;

        let targets = Array.isArray(packageNames) ? packageNames.filter(Boolean) : [];

        if (targets.length === 0 && (category === 'pending' || category === 'completed' || category === 'removed' || category === 'uninstalled')) {
            const statuses = category === 'pending'
                ? ['started', 'in_progress', 'pending', 'pending_proof', 'pending_upload', 'rejected']
                : category === 'removed'
                    ? ['removed']
                    : category === 'uninstalled'
                        ? ['uninstalled']
                        : ['completed', 'approved'];
            const docs = await SuperOfferHistory.find({
                ...userFilter,
                status: { $in: statuses }
            }).lean();
            targets = [...new Set(docs.map(d => d.packageName).filter(Boolean))];
        }

        if (targets.length > 0) {
            for (const pkg of targets) {
                try {
                    const dRes = await deductCoinsForRemovedSuperOffer(userId, pkg);
                    if (dRes && dRes.deducted) {
                        totalCoinsDeducted += (dRes.coins || 0);
                    }
                } catch (dErr) {
                    console.error('⚠️ Error deducting coins during clear:', dErr.message);
                }
            }

            const pkgRegexes = targets.map(p => new RegExp('^' + String(p).replace(/[-\/\\^$*+?.()|[\]{}]/g, '\\$&') + '$', 'i'));
            const offerIdRegexes = targets.map(p => new RegExp(String(p).replace(/[-\/\\^$*+?.()|[\]{}]/g, '\\$&'), 'i'));

            const hRes = await SuperOfferHistory.deleteMany({
                $and: [
                    userFilter,
                    {
                        $or: [
                            { packageName: { $in: pkgRegexes } },
                            { appName: { $in: pkgRegexes } },
                            { offerId: { $in: offerIdRegexes } }
                        ]
                    }
                ]
            });

            const pRes = await ScreenshotProof.deleteMany({
                $and: [
                    userFilter,
                    {
                        $or: [
                            { offerId: { $in: offerIdRegexes } },
                            { appName: { $in: pkgRegexes } }
                        ]
                    }
                ]
            });

            deletedCount = (hRes.deletedCount || 0) + (pRes.deletedCount || 0);
        } else if (category === 'all' || category === 'timeline') {
            const allDocs = await SuperOfferHistory.find(userFilter).lean();
            const allPkgs = [...new Set(allDocs.map(d => d.packageName).filter(Boolean))];
            for (const pkg of allPkgs) {
                try {
                    const dRes = await deductCoinsForRemovedSuperOffer(userId, pkg);
                    if (dRes && dRes.deducted) {
                        totalCoinsDeducted += (dRes.coins || 0);
                    }
                } catch (_) { }
            }

            const hRes = await SuperOfferHistory.deleteMany(userFilter);
            const pRes = await ScreenshotProof.deleteMany(userFilter);
            deletedCount = (hRes.deletedCount || 0) + (pRes.deletedCount || 0);
        }

        // Check if any active/pending super offers remain
        const remainingPendingCount = await SuperOfferHistory.countDocuments({
            ...userFilter,
            status: { $in: ['started', 'in_progress', 'pending', 'pending_proof', 'pending_upload'] }
        });

        if (remainingPendingCount === 0 || category === 'pending' || category === 'all') {
            await User.updateMany(
                {
                    $or: [
                        { userId: { $in: uidList } },
                        { email: { $in: uidList } },
                        { gmail: { $in: uidList } }
                    ]
                },
                {
                    $set: {
                        isSuperOfferUnlocked: false,
                        superOfferUnlockedAt: null,
                        superOfferUnlockedMethod: null
                    }
                }
            ).catch(() => { });
            await snapshotService.closeActiveForUsers(uidList, 'removed').catch(() => { });
        }

        // Invalidate Redis caches for all userId variations
        try {
            const cacheService = require('../../services/cacheService');
            if (cacheService && cacheService.del) {
                for (const u of uidList) {
                    await cacheService.del('so_user_' + u);
                    await cacheService.del('user_data_' + u);
                }
            }
        } catch (_) { }

        const msg = deletedCount > 0
            ? `Successfully cleared ${deletedCount} record(s)${totalCoinsDeducted > 0 ? ` and deducted ${totalCoinsDeducted} coins` : ''}.`
            : 'No matching records found to clear.';

        return res.json({
            success: true,
            message: msg,
            deletedCount,
            coinsDeducted: totalCoinsDeducted
        });
    } catch (err) {
        console.error('🔥 Error clearing super offer records:', err);
        return res.status(500).json({ success: false, message: 'Server error clearing records' });
    }
});

// ARROW WAVE PAGE (with legacy /diamond-catch alias)
router.get(['/arrow-wave', '/diamond-catch'], adminAuth, checkPermission('arrowWave', 'diamondCatch', 'dailyTasks', 'appConfig'), async (req, res) => {
    try {
        await connectMongo();
        const appDataDoc = await AppData.findOne({ key: 'appData' }).lean();
        const superOfferConfig = appDataDoc?.config?.superOfferConfig || {};

        res.render('arrow-wave/manage', {
            config: superOfferConfig,
            activePage: 'arrow-wave',
            photo: req.admin && req.admin.username ? req.admin.username.charAt(0).toUpperCase() : 'A',
            admin: req.admin
        });
    } catch (err) {
        console.error('❌ Error rendering Arrow Wave Page:', err);
        res.status(500).send('Internal Server Error');
    }
});

// MANAGE APP SETTINGS PAGE
router.get('/manage-app-settings', adminAuth, checkPermission('appConfig'), async (req, res) => {
    try {
        await connectMongo();
        const firebaseServices = req.firebaseServices || [];
        const activeApp = pickFirebaseService(firebaseServices, req.query.appName) || firebaseServices[0] || {};

        res.render('app-settings/manage', {
            firebaseServices,
            activeAppName: activeApp.appName,
            activePage: 'app-settings',
            photo: req.admin && req.admin.username ? req.admin.username.charAt(0).toUpperCase() : 'A',
            admin: req.admin
        });
    } catch (err) {
        console.error('❌ Error rendering Manage App Settings:', err);
        res.status(500).send('Internal Server Error');
    }
});

// ALERTS MANAGEMENT PAGE & API
router.get('/alerts-management', adminAuth, checkPermission('appConfig'), async (req, res) => {
    try {
        res.render('alerts-management', {
            activePage: 'alerts-management',
            photo: req.admin && req.admin.username ? req.admin.username.charAt(0).toUpperCase() : 'A',
            admin: req.admin
        });
    } catch (err) {
        console.error('❌ Error rendering Alerts Management:', err);
        res.status(500).send('Internal Server Error');
    }
});

router.get('/api/alerts-config', adminAuth, checkPermission('appConfig'), async (req, res) => {
    try {
        await connectMongo();
        const AlertConfig = require('../admin/models/alertConfig');
        const { DEFAULT_TEMPLATES } = require('../services/alertService');
        let config = await AlertConfig.findOne({ key: 'alertsConfig' }).lean();
        if (!config) {
            config = {
                key: 'alertsConfig',
                telegramBotToken: '',
                telegramChatId: '',
                alerts: {
                    dailyTaskAdded: false,
                    pendingPaymentsCleared: false,
                    maintenanceToggled: false,
                    appUpdatePublished: false,
                },
                templates: { ...DEFAULT_TEMPLATES },
            };
        }
        res.json({ success: true, config, defaultTemplates: DEFAULT_TEMPLATES });
    } catch (err) {
        res.status(500).json({ success: false, message: 'Failed to load alerts config' });
    }
});

router.post('/api/alerts-config/save', adminAuth, checkPermission('appConfig'), async (req, res) => {
    try {
        await connectMongo();
        const AlertConfig = require('../admin/models/alertConfig');
        const { telegramBotToken, telegramChatId, alerts, templates } = req.body || {};
        const a = alerts && typeof alerts === 'object' ? alerts : {};
        const t = templates && typeof templates === 'object' ? templates : {};

        const config = await AlertConfig.findOneAndUpdate(
            { key: 'alertsConfig' },
            {
                $set: {
                    telegramBotToken: String(telegramBotToken || '').trim(),
                    telegramChatId: String(telegramChatId || '').trim(),
                    alerts: {
                        dailyTaskAdded: Boolean(a.dailyTaskAdded),
                        pendingPaymentsCleared: Boolean(a.pendingPaymentsCleared),
                        maintenanceToggled: Boolean(a.maintenanceToggled),
                        appUpdatePublished: Boolean(a.appUpdatePublished),
                    },
                    templates: {
                        dailyTaskAdded: String(t.dailyTaskAdded || ''),
                        pendingPaymentsCleared: String(t.pendingPaymentsCleared || ''),
                        maintenanceToggled: String(t.maintenanceToggled || ''),
                        appUpdatePublished: String(t.appUpdatePublished || ''),
                    }
                }
            },
            { upsert: true, new: true }
        );

        res.json({ success: true, message: 'Alert settings saved successfully!', config });
    } catch (err) {
        res.status(500).json({ success: false, message: err.message || 'Failed to save alert settings' });
    }
});

router.post('/api/alerts-config/test', adminAuth, checkPermission('appConfig'), async (req, res) => {
    try {
        const { sendTelegramAlert } = require('../services/alertService');
        const result = await sendTelegramAlert('test', {}, { forceTest: true });
        if (!result.success) {
            return res.status(400).json(result);
        }
        res.json(result);
    } catch (err) {
        res.status(500).json({ success: false, message: err.message || 'Failed to send test alert' });
    }
});

// NOTIFICATION MANAGER (CRON PUSH NOTIFICATIONS)
router.get('/notification-manager', adminAuth, checkPermission('appConfig', 'notifications'), async (req, res) => {
    try {
        res.render('notification-manager', {
            activePage: 'notification-manager',
            photo: req.admin && req.admin.username ? req.admin.username.charAt(0).toUpperCase() : 'A',
            admin: req.admin
        });
    } catch (err) {
        console.error('❌ Error rendering Notification Manager:', err);
        res.status(500).send('Internal Server Error');
    }
});

router.get('/api/notification-manager/config', adminAuth, checkPermission('appConfig', 'notifications'), async (req, res) => {
    try {
        const { ensureCronConfigSeeded } = require('../admin/cron/hourlyNotificationCron');
        const cfg = await ensureCronConfigSeeded();
        res.json({ success: true, config: cfg.toObject ? cfg.toObject() : cfg });
    } catch (err) {
        res.status(500).json({ success: false, message: err.message || 'Failed to load notification manager config' });
    }
});

router.post('/api/notification-manager/save-settings', adminAuth, checkPermission('appConfig', 'notifications'), async (req, res) => {
    try {
        const cron = require('node-cron');
        const NotificationCronConfig = require('../admin/models/notificationCronConfig');
        const { ensureCronConfigSeeded, reloadNotificationCron } = require('../admin/cron/hourlyNotificationCron');

        const enabled = Boolean(req.body?.enabled);
        const cronPattern = String(req.body?.cronPattern || '0 */3 * * *').trim();
        if (!cron.validate(cronPattern)) {
            return res.status(400).json({ success: false, message: 'Invalid cron pattern (e.g. 0 */3 * * *)' });
        }

        await ensureCronConfigSeeded();
        const cfg = await NotificationCronConfig.findOneAndUpdate(
            { key: 'pushCronConfig' },
            { $set: { enabled, cronPattern } },
            { new: true }
        );
        await reloadNotificationCron();
        res.json({ success: true, message: 'Cron settings saved & reloaded!', config: cfg });
    } catch (err) {
        res.status(500).json({ success: false, message: err.message || 'Failed to save cron settings' });
    }
});

router.post('/api/notification-manager/save-item', adminAuth, checkPermission('appConfig', 'notifications'), async (req, res) => {
    try {
        const NotificationCronConfig = require('../admin/models/notificationCronConfig');
        const { ensureCronConfigSeeded } = require('../admin/cron/hourlyNotificationCron');
        const { id, category, title, body, enabled } = req.body || {};

        const cleanTitle = String(title || '').trim();
        const cleanBody = String(body || '').trim();
        const cleanCat = ['morning', 'afternoon', 'evening', 'night', 'general'].includes(category) ? category : 'general';
        if (!cleanTitle || !cleanBody) {
            return res.status(400).json({ success: false, message: 'Title and body are required' });
        }

        const cfg = await ensureCronConfigSeeded();
        if (id) {
            const item = cfg.notifications.id(id);
            if (!item) {
                return res.status(404).json({ success: false, message: 'Notification item not found' });
            }
            item.category = cleanCat;
            item.title = cleanTitle;
            item.body = cleanBody;
            item.enabled = enabled !== false;
        } else {
            cfg.notifications.unshift({
                category: cleanCat,
                title: cleanTitle,
                body: cleanBody,
                enabled: enabled !== false,
            });
        }
        await cfg.save();
        res.json({ success: true, message: 'Notification saved!', config: cfg });
    } catch (err) {
        res.status(500).json({ success: false, message: err.message || 'Failed to save notification' });
    }
});

router.post('/api/notification-manager/delete-item', adminAuth, checkPermission('appConfig', 'notifications'), async (req, res) => {
    try {
        const NotificationCronConfig = require('../admin/models/notificationCronConfig');
        const { id } = req.body || {};
        if (!id) return res.status(400).json({ success: false, message: 'id is required' });
        await NotificationCronConfig.updateOne(
            { key: 'pushCronConfig' },
            { $pull: { notifications: { _id: id } } }
        );
        res.json({ success: true, message: 'Notification deleted!' });
    } catch (err) {
        res.status(500).json({ success: false, message: err.message || 'Failed to delete notification' });
    }
});

router.post('/api/notification-manager/send-now', adminAuth, checkPermission('appConfig', 'notifications'), async (req, res) => {
    try {
        const { ensureCronConfigSeeded, sendHourlyNotification } = require('../admin/cron/hourlyNotificationCron');
        const itemId = String(req.body?.itemId || '').trim();
        let forceNotification = null;
        if (itemId) {
            const cfg = await ensureCronConfigSeeded();
            const item = cfg.notifications.id(itemId);
            if (!item) return res.status(404).json({ success: false, message: 'Notification not found' });
            forceNotification = { category: item.category, title: item.title, body: item.body };
        }
        const result = await sendHourlyNotification({ forceNotification, ignoreEnabled: true });
        if (!result.success) return res.status(400).json(result);
        res.json(result);
    } catch (err) {
        res.status(500).json({ success: false, message: err.message || 'Failed to send notification' });
    }
});

// SECTION 2: BULK LINK NOTIFICATIONS (CRON)
router.post('/api/notification-manager/link-section/save-settings', adminAuth, checkPermission('appConfig', 'notifications'), async (req, res) => {
    try {
        const cron = require('node-cron');
        const NotificationCronConfig = require('../admin/models/notificationCronConfig');
        const { ensureCronConfigSeeded, reloadNotificationCron } = require('../admin/cron/hourlyNotificationCron');

        const enabled = Boolean(req.body?.enabled);
        const cronPattern = String(req.body?.cronPattern || '0 */3 * * *').trim();
        if (!cron.validate(cronPattern)) {
            return res.status(400).json({ success: false, message: 'Invalid cron pattern (e.g. 0 */3 * * *)' });
        }

        const rawLinks = Array.isArray(req.body?.links)
            ? req.body.links
            : String(req.body?.linksText || '').split('\n');
        const links = rawLinks.map(l => String(l || '').trim()).filter(Boolean);

        await ensureCronConfigSeeded();
        const cfg = await NotificationCronConfig.findOneAndUpdate(
            { key: 'pushCronConfig' },
            {
                $set: {
                    'linkSection.enabled': enabled,
                    'linkSection.cronPattern': cronPattern,
                    'linkSection.links': links,
                }
            },
            { new: true }
        );
        await reloadNotificationCron();
        res.json({ success: true, message: 'Link notification cron settings saved!', config: cfg });
    } catch (err) {
        res.status(500).json({ success: false, message: err.message || 'Failed to save link settings' });
    }
});

router.post('/api/notification-manager/link-section/bulk-add', adminAuth, checkPermission('appConfig', 'notifications'), async (req, res) => {
    try {
        const { ensureCronConfigSeeded } = require('../admin/cron/hourlyNotificationCron');
        const rawText = String(req.body?.bulkText || '').trim();
        const items = Array.isArray(req.body?.items) ? req.body.items : [];

        const parsed = [];
        if (items.length > 0) {
            for (const it of items) {
                const t = String(it?.title || '').trim();
                const b = String(it?.body || '').trim();
                if (t && b) parsed.push({ title: t, body: b, enabled: it?.enabled !== false });
            }
        } else if (rawText) {
            for (const line of rawText.split('\n')) {
                const trimmed = line.trim();
                if (!trimmed) continue;
                const parts = trimmed.split('|').map(s => s.trim());
                if (parts.length >= 2 && parts[0] && parts[1]) {
                    parsed.push({
                        title: parts[0],
                        body: parts[1],
                        buttonText: parts[2] || '',
                        enabled: true
                    });
                } else {
                    parsed.push({ title: trimmed, body: 'Tap to open & earn rewards! {link}', buttonText: '', enabled: true });
                }
            }
        }

        if (parsed.length === 0) {
            return res.status(400).json({ success: false, message: 'No valid notifications found. Use "Title | Body" per line.' });
        }

        const cfg = await ensureCronConfigSeeded();
        if (!cfg.linkSection) cfg.linkSection = { enabled: false, cronPattern: '0 */3 * * *', links: [], notifications: [] };
        cfg.linkSection.notifications.unshift(...parsed);
        await cfg.save();

        res.json({ success: true, count: parsed.length, message: `Added ${parsed.length} link notification(s)!`, config: cfg });
    } catch (err) {
        res.status(500).json({ success: false, message: err.message || 'Failed to bulk add notifications' });
    }
});

router.post('/api/notification-manager/link-section/save-item', adminAuth, checkPermission('appConfig', 'notifications'), async (req, res) => {
    try {
        const { ensureCronConfigSeeded } = require('../admin/cron/hourlyNotificationCron');
        const { id, title, body, buttonText, enabled } = req.body || {};
        const cleanTitle = String(title || '').trim();
        const cleanBody = String(body || '').trim();
        const cleanBtn = String(buttonText || '').trim();
        if (!cleanTitle || !cleanBody) {
            return res.status(400).json({ success: false, message: 'Title and body are required' });
        }

        const cfg = await ensureCronConfigSeeded();
        if (!cfg.linkSection) cfg.linkSection = { enabled: false, cronPattern: '0 */3 * * *', links: [], notifications: [] };
        if (id) {
            const item = cfg.linkSection.notifications.id(id);
            if (!item) return res.status(404).json({ success: false, message: 'Link notification not found' });
            item.title = cleanTitle;
            item.body = cleanBody;
            item.buttonText = cleanBtn;
            item.enabled = enabled !== false;
        } else {
            cfg.linkSection.notifications.unshift({ title: cleanTitle, body: cleanBody, buttonText: cleanBtn, enabled: enabled !== false });
        }
        await cfg.save();
        res.json({ success: true, message: 'Link notification saved!', config: cfg });
    } catch (err) {
        res.status(500).json({ success: false, message: err.message || 'Failed to save link notification' });
    }
});

router.post('/api/notification-manager/link-section/delete-item', adminAuth, checkPermission('appConfig', 'notifications'), async (req, res) => {
    try {
        const NotificationCronConfig = require('../admin/models/notificationCronConfig');
        const { id } = req.body || {};
        if (!id) return res.status(400).json({ success: false, message: 'id is required' });
        await NotificationCronConfig.updateOne(
            { key: 'pushCronConfig' },
            { $pull: { 'linkSection.notifications': { _id: id } } }
        );
        res.json({ success: true, message: 'Link notification deleted!' });
    } catch (err) {
        res.status(500).json({ success: false, message: err.message || 'Failed to delete link notification' });
    }
});

router.post('/api/notification-manager/link-section/send-now', adminAuth, checkPermission('appConfig', 'notifications'), async (req, res) => {
    try {
        const { ensureCronConfigSeeded, sendLinkNotification } = require('../admin/cron/hourlyNotificationCron');
        const itemId = String(req.body?.itemId || '').trim();
        let forceNotification = null;
        if (itemId) {
            const cfg = await ensureCronConfigSeeded();
            const item = cfg.linkSection?.notifications?.id(itemId);
            if (!item) return res.status(404).json({ success: false, message: 'Link notification not found' });
            forceNotification = { title: item.title, body: item.body, buttonText: item.buttonText || '' };
        }
        const result = await sendLinkNotification({ forceNotification, ignoreEnabled: true });
        if (!result.success) return res.status(400).json(result);
        res.json(result);
    } catch (err) {
        res.status(500).json({ success: false, message: err.message || 'Failed to send link notification' });
    }
});

// MANAGE OFFERWALL PAGE
router.get('/manage-offerwall', adminAuth, checkPermission('offerwall', 'dailyTasks', 'appConfig'), async (req, res) => {
    try {
        await connectMongo();
        const firebaseServices = req.firebaseServices || [];
        const activeApp = pickFirebaseService(firebaseServices, req.query.appName) || firebaseServices[0] || {};

        res.render('app-settings/offerwall', {
            firebaseServices,
            activeAppName: activeApp.appName,
            activePage: 'offerwall',
            photo: req.admin && req.admin.username ? req.admin.username.charAt(0).toUpperCase() : 'A',
            admin: req.admin
        });
    } catch (err) {
        console.error('❌ Error rendering Manage Offerwalls:', err);
        res.status(500).send('Internal Server Error');
    }
});

// MANAGE SURVEY PAGE
router.get('/manage-survey', adminAuth, checkPermission('survey', 'dailyTasks', 'appConfig'), async (req, res) => {
    try {
        await connectMongo();
        const firebaseServices = req.firebaseServices || [];
        const activeApp = pickFirebaseService(firebaseServices, req.query.appName) || firebaseServices[0] || {};

        res.render('app-settings/survey', {
            firebaseServices,
            activeAppName: activeApp.appName,
            activePage: 'survey',
            photo: req.admin && req.admin.username ? req.admin.username.charAt(0).toUpperCase() : 'A',
            admin: req.admin
        });
    } catch (err) {
        console.error('❌ Error rendering Manage Surveys:', err);
        res.status(500).send('Internal Server Error');
    }
});

// MANAGE DAILY CHECK-IN & FOLLOW PAGE
router.get('/manage-daily-checkin-follow', adminAuth, checkPermission('dailyCheckinFollow', 'dailyTasks', 'appConfig'), async (req, res) => {
    try {
        await connectMongo();
        const firebaseServices = req.firebaseServices || [];
        const activeApp = pickFirebaseService(firebaseServices, req.query.appName) || firebaseServices[0] || {};

        res.render('app-settings/daily-checkin-follow', {
            firebaseServices,
            activeAppName: activeApp.appName,
            activePage: 'daily-checkin-follow',
            photo: req.admin && req.admin.username ? req.admin.username.charAt(0).toUpperCase() : 'A',
            admin: req.admin
        });
    } catch (err) {
        console.error('❌ Error rendering Manage Daily Check-in & Follow:', err);
        res.status(500).send('Internal Server Error');
    }
});

// MORE APPS STANDALONE ADMIN PAGE
router.get('/more-apps-admin', adminAuth, checkPermission('moreApps', 'appConfig'), async (req, res) => {
    try {
        await connectMongo();
        const appDataDoc = await AppData.findOne({ key: 'appData' }).lean();
        const config = appDataDoc?.config || {};
        const moreApps = Array.isArray(config.moreApps) ? config.moreApps : (Array.isArray(config.ourApps) ? config.ourApps : []);

        res.render('app-settings/more-apps', {
            moreApps,
            activePage: 'more-apps',
            photo: req.admin && req.admin.username ? req.admin.username.charAt(0).toUpperCase() : 'A',
            admin: req.admin
        });
    } catch (err) {
        console.error('❌ Error rendering More Apps Admin:', err);
        res.status(500).send('Internal Server Error');
    }
});

// SAVE MORE APPS STANDALONE ROUTE
router.post('/more-apps-admin/save', adminAuth, checkPermission('moreApps', 'appConfig'), async (req, res) => {
    try {
        await connectMongo();
        const moreApps = Array.isArray(req.body?.moreApps) ? req.body.moreApps : [];

        let appDataDoc = await AppData.findOne({ key: 'appData' });
        const existingConfig = appDataDoc?.config || {};
        const updatedConfig = { ...existingConfig, moreApps: moreApps, ourApps: moreApps };

        await AppData.findOneAndUpdate(
            { key: 'appData' },
            { config: updatedConfig, updatedAt: new Date() },
            { upsert: true }
        );

        await cacheService.del('global:appData');

        return res.json({
            success: true,
            message: 'More Apps saved successfully!',
            moreApps: moreApps
        });
    } catch (err) {
        console.error('❌ Error saving More Apps:', err);
        return res.status(500).json({ success: false, message: 'Failed to save More Apps' });
    }
});

// APP DATA: GET CONFIGS
router.get('/app-data-config', adminAuth, checkPermission('appConfig', 'offerwall', 'survey', 'dailyCheckinFollow', 'arrowWave', 'diamondCatch', 'superOffer', 'dailyTasks'), async (req, res) => {
    try {
        await connectMongo();
        const [appDataDoc, offersDoc, referralDoc] = await Promise.all([
            AppData.findOne({ key: 'appData' }).lean(),
            OffersSettings.findOne({ key: 'offersSettings' }).lean(),
            ReferralSettings.findOne({ key: 'referralSettings' }).lean(),
        ]);

        let appData = {
            ...(appDataDoc?.config || {}),
            conversionRate: Number(appDataDoc?.config?.conversionRate || appDataDoc?.conversionRate || 150),
            showCoinConversionRate: Boolean(appDataDoc?.config?.showCoinConversionRate ?? appDataDoc?.showCoinConversionRate ?? false),
            oneSignalAppId: String(appDataDoc?.config?.oneSignalAppId !== undefined ? appDataDoc.config.oneSignalAppId : (appDataDoc?.oneSignalAppId || '')).trim(),
            oneSignalApiKey: String(appDataDoc?.config?.oneSignalApiKey !== undefined ? appDataDoc.config.oneSignalApiKey : (appDataDoc?.oneSignalApiKey || '')).trim(),
        };
        let offersSettings = resolveOfferwallEnvFallbacks(offersDoc?.config || {});
        let referralSettings = referralDoc?.config || {};

        return res.json({
            success: true,
            app: 'Game_Dost',
            appData: serializeFirestoreValue(appData),
            offersSettings: serializeFirestoreValue(offersSettings),
            referralSettings: serializeFirestoreValue(referralSettings),
        });
    } catch (err) {
        console.error('❌ App data fetch error:', err);
        return res.status(500).json({
            success: false,
            message: 'Failed to fetch app data',
        });
    }
});

// APP DATA: UPDATE APP DATA DOC
// HOME SLIDER BANNERS: UPLOAD IMAGE FILE
const _homeBannerFs = require('fs');
const _homeBannerPath = require('path');
const _homeBannerMulter = require('multer');
const homeBannerUpload = _homeBannerMulter({
    storage: _homeBannerMulter.memoryStorage(),
    limits: { fileSize: 5 * 1024 * 1024 },
});

const HOME_BANNER_UPLOAD_DIR = _homeBannerPath.join(__dirname, '../public/uploads/home-banners');

function deleteLocalHomeBannerFile(imageUrl) {
    try {
        const raw = String(imageUrl || '').trim();
        if (!raw || !raw.includes('/uploads/home-banners/')) return false;
        const filename = _homeBannerPath.basename(raw.split('?')[0]);
        if (!filename || filename === '.' || filename === '..' || !/^[a-zA-Z0-9._-]+$/.test(filename)) return false;
        const fullPath = _homeBannerPath.join(HOME_BANNER_UPLOAD_DIR, filename);
        if (!fullPath.startsWith(HOME_BANNER_UPLOAD_DIR + _homeBannerPath.sep)) return false;
        if (_homeBannerFs.existsSync(fullPath)) {
            _homeBannerFs.unlinkSync(fullPath);
            return true;
        }
    } catch (err) {
        console.warn('⚠️ Failed to delete home banner file:', err?.message);
    }
    return false;
}

router.post(
    '/app-data-config/home-banners/upload',
    adminAuth,
    checkPermission('appConfig', 'superOffer', 'arrowWave', 'diamondCatch', 'dailyCheckinFollow', 'dailyTasks'),
    homeBannerUpload.single('image'),
    async (req, res) => {
        try {
            if (!req.file) {
                return res.status(400).json({ success: false, message: 'Please select an image file' });
            }
            const allowedExt = {
                'image/jpeg': '.jpg',
                'image/jpg': '.jpg',
                'image/png': '.png',
                'image/webp': '.webp',
                'image/gif': '.gif',
            };
            const ext = allowedExt[String(req.file.mimetype || '').toLowerCase()];
            if (!ext) {
                return res.status(400).json({ success: false, message: 'Only JPG, PNG, WEBP, or GIF images are allowed' });
            }

            if (!_homeBannerFs.existsSync(HOME_BANNER_UPLOAD_DIR)) {
                _homeBannerFs.mkdirSync(HOME_BANNER_UPLOAD_DIR, { recursive: true });
            }

            const filename = `banner_${Date.now()}_${Math.floor(1000 + Math.random() * 9000)}${ext}`;
            const fullPath = _homeBannerPath.join(HOME_BANNER_UPLOAD_DIR, filename);
            _homeBannerFs.writeFileSync(fullPath, req.file.buffer);

            const protocol = req.headers['x-forwarded-proto'] || req.protocol || 'https';
            const host = req.headers['x-forwarded-host'] || req.get('host') || 'gamedost.zodplaygames.com';
            const relPath = `/uploads/home-banners/${filename}`;
            const imageUrl = `${protocol}://${host}${relPath}`;

            // If replacing an existing uploaded file, clean up old one safely
            if (req.body && req.body.oldImageUrl) {
                deleteLocalHomeBannerFile(req.body.oldImageUrl);
            }

            return res.json({
                success: true,
                message: 'Banner image uploaded successfully',
                imageUrl,
                path: relPath,
            });
        } catch (err) {
            console.error('🔥 Error uploading home banner image:', err);
            return res.status(500).json({ success: false, message: 'Failed to upload image: ' + err.message });
        }
    }
);

router.post(
    '/app-data-config/home-banners/delete-file',
    adminAuth,
    checkPermission('appConfig', 'superOffer', 'arrowWave', 'diamondCatch', 'dailyCheckinFollow', 'dailyTasks'),
    async (req, res) => {
        try {
            const imageUrl = String(req.body?.imageUrl || '').trim();
            const deleted = deleteLocalHomeBannerFile(imageUrl);
            return res.json({
                success: true,
                deleted,
                message: deleted ? 'Uploaded image deleted' : 'No local uploaded file to delete',
            });
        } catch (err) {
            console.error('🔥 Error deleting home banner image:', err);
            return res.status(500).json({ success: false, message: 'Failed to delete image' });
        }
    }
);

router.post('/app-data-config/app-data', adminAuth, checkPermission('appConfig', 'superOffer', 'arrowWave', 'diamondCatch', 'dailyCheckinFollow', 'dailyTasks'), async (req, res) => {
    try {
        await connectMongo();
        const normalized = normalizeAppDataPayload(req.body?.appData || {});
        if (!normalized.ok) {
            return res.status(400).json({ success: false, message: normalized.message });
        }

        let appDataDoc = await AppData.findOne({ key: 'appData' });
        const existingConfig = appDataDoc?.config || {};
        const updatedConfig = { ...existingConfig };
        for (const [key, val] of Object.entries(normalized.updates)) {
            if (key === 'screenBanners') {
                updatedConfig[key] = val;
            } else if (existingConfig[key] && typeof existingConfig[key] === 'object' && !Array.isArray(existingConfig[key]) &&
                val && typeof val === 'object' && !Array.isArray(val)) {
                updatedConfig[key] = { ...existingConfig[key], ...val };
            } else {
                updatedConfig[key] = val;
            }
        }

        const updateDoc = {
            config: updatedConfig,
            updatedAt: new Date()
        };
        if (updatedConfig.oneSignalAppId !== undefined) {
            updateDoc.oneSignalAppId = updatedConfig.oneSignalAppId;
        }
        if (updatedConfig.oneSignalApiKey !== undefined) {
            updateDoc.oneSignalApiKey = updatedConfig.oneSignalApiKey;
        }
        if (updatedConfig.conversionRate !== undefined) {
            updateDoc.conversionRate = updatedConfig.conversionRate;
        }
        if (updatedConfig.showCoinConversionRate !== undefined) {
            updateDoc.showCoinConversionRate = updatedConfig.showCoinConversionRate;
        }

        await AppData.findOneAndUpdate(
            { key: 'appData' },
            updateDoc,
            { upsert: true }
        );

        await cacheService.del('global:appData');
        await cacheService.del('arrowwave:config');
        await cacheService.del('diamondcatch:config');

        // 🔔 Telegram Group Alerts: Maintenance Mode & App Update
        try {
            const { sendTelegramAlert } = require('../services/alertService');
            const prevMaint = Boolean(existingConfig.maintenanceConfig && existingConfig.maintenanceConfig.enabled);
            const nextMaint = Boolean(updatedConfig.maintenanceConfig && updatedConfig.maintenanceConfig.enabled);
            if (normalized.updates.maintenanceConfig && prevMaint !== nextMaint) {
                setImmediate(() => {
                    sendTelegramAlert('maintenanceToggled', updatedConfig.maintenanceConfig).catch(() => {});
                });
            }

            const prevUpd = existingConfig.updateConfig || {};
            const nextUpd = updatedConfig.updateConfig || {};
            if (
                normalized.updates.updateConfig &&
                (Number(prevUpd.currentBuildNumber) !== Number(nextUpd.currentBuildNumber) ||
                    String(prevUpd.currentVersion || '') !== String(nextUpd.currentVersion || ''))
            ) {
                setImmediate(() => {
                    sendTelegramAlert('appUpdatePublished', nextUpd).catch(() => {});
                });
            }
        } catch (_) {}

        return res.json({
            success: true,
            message: 'appData updated successfully',
        });
    } catch (err) {
        console.error('❌ App data update error:', err);
        return res.status(500).json({ success: false, message: 'Failed to update appData' });
    }
});

// APP DATA: UPDATE ADS CONFIG & SETTINGS
router.post('/app-data-config/ads-settings', adminAuth, checkPermission('appConfig'), async (req, res) => {
    try {
        await connectMongo();
        const incomingAds = req.body?.adsConfig || req.body?.adsSettings || req.body || {};
        const normalized = normalizeAppDataPayload({ adsConfig: incomingAds });
        if (!normalized.ok) {
            return res.status(400).json({ success: false, message: normalized.message });
        }

        const adsConfig = normalized.updates.adsConfig || {};

        let appDataDoc = await AppData.findOne({ key: 'appData' });
        const existingConfig = appDataDoc?.config || {};
        const updatedConfig = {
            ...existingConfig,
            adsConfig: { ...(existingConfig.adsConfig || {}), ...adsConfig },
            adsSettings: { ...(existingConfig.adsSettings || {}), ...adsConfig },
        };

        await AppData.findOneAndUpdate(
            { key: 'appData' },
            { config: updatedConfig, updatedAt: new Date() },
            { upsert: true }
        );

        await cacheService.del('global:appData');

        return res.json({
            success: true,
            message: 'Ads Configuration saved successfully',
            adsConfig,
            adsSettings: adsConfig,
        });
    } catch (err) {
        console.error('❌ Ads configuration update error:', err);
        return res.status(500).json({ success: false, message: 'Failed to update Ads Configuration' });
    }
});

// GET BANNER CLICK STATS
router.get('/admin/banner-stats', adminAuth, checkPermission('appConfig'), async (req, res) => {
    try {
        await connectMongo();
        const screenKey = String(req.query.screenKey || '').trim();
        if (!screenKey) {
            return res.status(400).json({ success: false, message: 'screenKey is required' });
        }

        const now = new Date();
        const istOffset = 5.5 * 60 * 60 * 1000;
        const istNow = new Date(now.getTime() + istOffset);
        const todayStr = istNow.toISOString().slice(0, 10); // 'YYYY-MM-DD'

        const yesterdayDate = new Date(now.getTime() + istOffset - (24 * 60 * 60 * 1000));
        const yesterdayStr = yesterdayDate.toISOString().slice(0, 10);

        const startDate = String(req.query.startDate || '').trim();
        const endDate = String(req.query.endDate || '').trim();

        const matchFilter = { screenKey };
        if (startDate && endDate) {
            matchFilter.date = { $gte: startDate, $lte: endDate };
        } else if (startDate) {
            matchFilter.date = { $gte: startDate };
        } else if (endDate) {
            matchFilter.date = { $lte: endDate };
        }

        const [totalClicks, todayClicks, yesterdayClicks, distinctUsers, filteredClicks, filteredDistinctUsers, dateLogs] = await Promise.all([
            BannerClickLogs.countDocuments({ screenKey }),
            BannerClickLogs.countDocuments({ screenKey, date: todayStr }),
            BannerClickLogs.countDocuments({ screenKey, date: yesterdayStr }),
            BannerClickLogs.distinct('userId', { screenKey, userId: { $ne: '' } }),
            (startDate || endDate) ? BannerClickLogs.countDocuments(matchFilter) : null,
            (startDate || endDate) ? BannerClickLogs.distinct('userId', { ...matchFilter, userId: { $ne: '' } }) : null,
            BannerClickLogs.aggregate([
                { $match: matchFilter },
                {
                    $group: {
                        _id: '$date',
                        clicks: { $sum: 1 },
                        uniqueUsers: { $addToSet: '$userId' },
                    }
                },
                { $sort: { _id: -1 } },
                { $limit: 100 }
            ])
        ]);

        const dateWise = dateLogs.map(d => ({
            date: d._id,
            clicks: d.clicks,
            uniqueUsers: (d.uniqueUsers || []).filter(Boolean).length
        }));

        return res.json({
            success: true,
            screenKey,
            todayDate: todayStr,
            yesterdayDate: yesterdayStr,
            startDate: startDate || null,
            endDate: endDate || null,
            stats: {
                totalClicks,
                uniqueUsers: distinctUsers.length,
                todayClicks,
                yesterdayClicks,
                filteredClicks: filteredClicks !== null ? filteredClicks : totalClicks,
                filteredUniqueUsers: filteredDistinctUsers !== null ? filteredDistinctUsers.length : distinctUsers.length,
                dateWise,
            }
        });
    } catch (err) {
        console.error('❌ Error fetching banner stats:', err);
        return res.status(500).json({ success: false, message: 'Failed to fetch banner stats' });
    }
});

// UPDATE DAILY TASK SECTION TITLE
router.post('/update-daily-task-title', adminAuth, async (req, res) => {
    try {
        await connectMongo();
        const rawTitle = (req.body?.title || '').trim();
        const title = rawTitle || 'Daily Task';

        let appDataDoc = await AppData.findOne({ key: 'appData' });
        const existingConfig = appDataDoc?.config || {};
        const updatedConfig = { ...existingConfig, dailyTaskTitle: title };

        await AppData.findOneAndUpdate(
            { key: 'appData' },
            { config: updatedConfig, updatedAt: new Date() },
            { upsert: true }
        );

        await cacheService.del('global:appData');

        return res.json({
            success: true,
            message: 'Daily Task title saved successfully!',
            title: title
        });
    } catch (err) {
        console.error('❌ Error updating Daily Task title:', err);
        return res.status(500).json({ success: false, message: 'Failed to update Daily Task title' });
    }
});

// APP DATA: UPDATE OFFERS SETTINGS
router.post('/app-data-config/offers-settings', adminAuth, checkPermission('appConfig', 'offerwall', 'survey', 'dailyTasks'), async (req, res) => {
    try {
        await connectMongo();
        const normalized = normalizeOffersSettingsPayload(req.body?.offersSettings || {});
        if (!normalized.ok) {
            return res.status(400).json({ success: false, message: normalized.message });
        }

        let offersDoc = await OffersSettings.findOne({ key: 'offersSettings' });
        const existingConfig = offersDoc?.config || {};

        // Determine category of the incoming save request (from payload or explicit req.body.category)
        let targetCategory = req.body?.category || 'task';
        for (const val of Object.values(normalized.offersSettings || {})) {
            if (val.category) {
                targetCategory = val.category;
                break;
            }
        }

        // Build the new merged configuration
        const mergedOffers = {};

        // 1. Keep keys from existingConfig that do NOT belong to the targetCategory
        for (const [key, val] of Object.entries(existingConfig)) {
            const SURVEY_PROVIDERS = ['cpxresearch', 'bitlabs', 'pollfish', 'inbrain', 'tapresearch', 'theoremreach', 'yuno'];
            const cleanKey = key.toLowerCase().replace(/[\s\-_]/g, '');
            const itemCategory = val.category || (SURVEY_PROVIDERS.includes(cleanKey) ? 'survey' : 'task');

            if (itemCategory !== targetCategory) {
                mergedOffers[key] = val;
            }
        }

        // 2. Add all incoming settings (this replaces/adds targetCategory ones, and drops deleted ones)
        for (const [key, val] of Object.entries(normalized.offersSettings || {})) {
            mergedOffers[key] = val;
        }

        await OffersSettings.findOneAndUpdate(
            { key: 'offersSettings' },
            { config: mergedOffers, updatedAt: new Date() },
            { upsert: true }
        );

        await cacheService.del('global:appData');

        return res.json({
            success: true,
            message: 'offersSettings updated successfully',
        });
    } catch (err) {
        console.error('❌ Offers settings update error:', err);
        return res.status(500).json({ success: false, message: 'Failed to update offers settings' });
    }
});

// APP DATA: UPDATE REFERRAL SETTINGS
router.post('/app-data-config/referral-settings', adminAuth, checkPermission('appConfig'), async (req, res) => {
    try {
        await connectMongo();
        const normalized = normalizeReferralSettingsPayload(req.body?.referralSettings || {});
        if (!normalized.ok) {
            return res.status(400).json({ success: false, message: normalized.message });
        }

        const existingDoc = await ReferralSettings.findOne({ key: 'referralSettings' }).lean();
        const existingConfig = existingDoc?.config || {};

        const finalConfig = {
            ...existingConfig,
            ...normalized.referralSettings,
            referredRewardEnabled: ('referredRewardEnabled' in (req.body?.referralSettings || {}))
                ? normalized.referralSettings.referredRewardEnabled
                : (existingConfig.referredRewardEnabled === true),
            referredRewardCoins: ('referredRewardCoins' in (req.body?.referralSettings || {}))
                ? normalized.referralSettings.referredRewardCoins
                : (Number(existingConfig.referredRewardCoins) || 0),
            missionsEnabled: ('missionsEnabled' in (req.body?.referralSettings || {}))
                ? normalized.referralSettings.missionsEnabled
                : (existingConfig.missionsEnabled === true),
            missionsSubtitle: ('missionsSubtitle' in (req.body?.referralSettings || {}))
                ? normalized.referralSettings.missionsSubtitle
                : (existingConfig.missionsSubtitle || existingConfig.missionsDescription || ''),
            missions: (Array.isArray(req.body?.referralSettings?.missions))
                ? normalized.referralSettings.missions
                : (existingConfig.missions || []),
        };

        await ReferralSettings.findOneAndUpdate(
            { key: 'referralSettings' },
            { config: finalConfig, updatedAt: new Date() },
            { upsert: true }
        );

        await cacheService.del('global:appData');

        return res.json({
            success: true,
            message: 'referralSettings updated successfully',
        });
    } catch (err) {
        console.error('❌ Referral settings update error:', err);
        return res.status(500).json({ success: false, message: 'Failed to update referral settings' });
    }
});

// APP DATA: UPDATE REFERRAL MISSIONS
router.post('/app-data-config/referral-missions', adminAuth, checkPermission('appConfig'), async (req, res) => {
    try {
        await connectMongo();
        const missionsEnabled = req.body?.missionsEnabled === true;
        const missionsSubtitle = typeof req.body?.missionsSubtitle === 'string'
            ? req.body.missionsSubtitle.trim()
            : (typeof req.body?.missionsDescription === 'string' ? req.body.missionsDescription.trim() : '');
        const rawMissions = Array.isArray(req.body?.missions) ? req.body.missions : [];

        const missions = [];
        for (const m of rawMissions) {
            const target = Number(m.target);
            const reward = Number(m.reward);
            const enabled = m.enabled !== false;
            const title = String(m.title || `Invite ${target} Friends`).trim();
            const criteriaType = ['direct', 'withdrawal', 'offerwall', 'survey', 'super_offer'].includes(m.criteriaType)
                ? m.criteriaType
                : 'direct';
            const criteriaCount = Number(m.criteriaCount) > 0 ? Math.max(1, Math.round(Number(m.criteriaCount))) : 1;

            if (Number.isFinite(target) && target > 0 && Number.isFinite(reward) && reward >= 0) {
                missions.push({
                    id: String(m.id || `mission_${target}_${criteriaType}`),
                    target,
                    reward,
                    criteriaType,
                    criteriaCount: criteriaType === 'direct' ? 1 : criteriaCount,
                    enabled,
                    title,
                });
            }
        }
        missions.sort((a, b) => a.target - b.target);

        // Fetch existing referralSettings to preserve firstLevel, secondLevel, thirdLevel
        const existingDoc = await ReferralSettings.findOne({ key: 'referralSettings' }).lean();
        const existingConfig = existingDoc?.config || {};

        const updatedConfig = {
            ...existingConfig,
            missionsEnabled,
            missionsSubtitle,
            missions,
        };

        await ReferralSettings.findOneAndUpdate(
            { key: 'referralSettings' },
            { config: updatedConfig, updatedAt: new Date() },
            { upsert: true }
        );

        await cacheService.del('global:appData');

        return res.json({
            success: true,
            message: 'Referral missions updated successfully',
            missionsEnabled,
            missionsSubtitle,
            missions,
        });
    } catch (err) {
        console.error('❌ Referral missions update error:', err);
        return res.status(500).json({ success: false, message: 'Failed to update referral missions' });
    }
});

// APP DATA: UPDATE SCREEN SETTINGS
router.post('/app-data-config/screen-settings', adminAuth, checkPermission('appConfig'), async (req, res) => {
    try {
        await connectMongo();
        const screenSettings = req.body?.screenSettings || {};
        if (!screenSettings || typeof screenSettings !== 'object' || Array.isArray(screenSettings)) {
            return res.status(400).json({ success: false, message: 'screenSettings must be an object' });
        }

        let appDataDoc = await AppData.findOne({ key: 'appData' });
        const existingConfig = appDataDoc?.config || {};

        const updatedConfig = {
            ...existingConfig,
            screenSettings: {
                ...(existingConfig.screenSettings || {}),
                ...screenSettings
            }
        };

        await AppData.findOneAndUpdate(
            { key: 'appData' },
            { config: updatedConfig, updatedAt: new Date() },
            { upsert: true }
        );

        await cacheService.del('global:appData');

        return res.json({
            success: true,
            message: 'Screen settings updated successfully',
            screenSettings: updatedConfig.screenSettings
        });
    } catch (err) {
        console.error('❌ Screen settings update error:', err);
        return res.status(500).json({ success: false, message: 'Failed to update screen settings' });
    }
});

// SEND NOTIFICATION
router.post('/send-notification', async (req, res, next) => {
    // 1. Check if it's a valid API request with x-admin-key from Cloud Functions
    const adminKey = req.headers['x-admin-key'];
    const validKey = process.env.ADMIN_SECRET_KEY || 'admin_sk_830238348d0c92b0aa01b4a7c6d7729c';
    if (adminKey && adminKey === validKey) {
        return next(); // Bypasses adminAuth and checkPermission
    }

    // 2. Otherwise, run normal adminAuth and checkPermission for the Admin UI
    adminAuth(req, res, () => {
        checkPermission('notifications')(req, res, next);
    });
}, async (req, res) => {
    try {
        const {
            title,
            body,
            image,
            big_picture,
            large_icon,
            playerId,
            userId,
            token,
            provider,
            type,
            data,
        } = req.body || {};

        const response = await sendNotificationViaApi({
            title,
            body,
            image: image || big_picture || large_icon,
            big_picture,
            large_icon,
            playerId,
            userId,
            token,
            provider,
            type,
            data,
        });

        res.status(200).json({
            success: true,
            provider: response.provider,
            data: response.data || response,
            firebase: response.firebase,
            onesignal: response.onesignal,
        });

    } catch (err) {
        console.error('❌ Notification error:', err?.response?.data || err?.message || err);

        res.status(500).json({
            success: false,
            message: err?.response?.data?.message || err?.message || 'Failed to send notification',
        });
    }
});

// API: CLEAR / RESET USER COINS (ALL, INCLUDE, OR EXCLUDE USERS)
router.post('/api/admin/clear-user-coins', adminAuth, checkPermission('appConfig'), async (req, res) => {
    try {
        const { mode, identifiers } = req.body || {};

        if (mode === 'all') {
            const result = await User.updateMany({}, { $set: { coins: 0 } });
            console.log(`[ADMIN COIN RESET] Cleared coins for ALL users by ${req.session?.adminUsername || 'Admin'}. Modified: ${result.modifiedCount}`);
            return res.status(200).json({
                success: true,
                message: `Successfully cleared coins to 0 for all users (${result.modifiedCount} accounts updated).`,
                modifiedCount: result.modifiedCount
            });
        } else if (mode === 'specific' || mode === 'include') {
            let list = [];
            if (typeof identifiers === 'string') {
                list = identifiers.split(/[\n,;]+/).map(s => s.trim()).filter(Boolean);
            } else if (Array.isArray(identifiers)) {
                list = identifiers.map(s => String(s).trim()).filter(Boolean);
            }

            if (!list.length) {
                return res.status(400).json({
                    success: false,
                    message: 'Please provide at least one valid Email or User ID.'
                });
            }

            const emailListLower = list.map(e => e.toLowerCase());
            const query = {
                $or: [
                    { email: { $in: emailListLower } },
                    { userId: { $in: list } },
                    { firebaseUid: { $in: list } },
                    { referralCode: { $in: list } },
                    { referCode: { $in: list } }
                ]
            };

            const result = await User.updateMany(query, { $set: { coins: 0 } });
            console.log(`[ADMIN COIN RESET] (INCLUDE) Cleared coins for specific users by ${req.session?.adminUsername || 'Admin'}. Targeted: ${list.length}, Modified: ${result.modifiedCount}`);

            return res.status(200).json({
                success: true,
                message: `Successfully reset coins to 0 for ${result.modifiedCount} included user(s) (out of ${list.length} provided).`,
                modifiedCount: result.modifiedCount,
                targetedCount: list.length
            });
        } else if (mode === 'exclude') {
            let list = [];
            if (typeof identifiers === 'string') {
                list = identifiers.split(/[\n,;]+/).map(s => s.trim()).filter(Boolean);
            } else if (Array.isArray(identifiers)) {
                list = identifiers.map(s => String(s).trim()).filter(Boolean);
            }

            if (!list.length) {
                return res.status(400).json({
                    success: false,
                    message: 'Please provide at least one Email or User ID to exclude (protect).'
                });
            }

            const emailListLower = list.map(e => e.toLowerCase());
            const query = {
                $and: [
                    { email: { $nin: emailListLower } },
                    { userId: { $nin: list } },
                    { firebaseUid: { $nin: list } },
                    { referralCode: { $nin: list } },
                    { referCode: { $nin: list } }
                ]
            };

            const result = await User.updateMany(query, { $set: { coins: 0 } });
            console.log(`[ADMIN COIN RESET] (EXCLUDE) Cleared coins for all users EXCEPT ${list.length} accounts by ${req.session?.adminUsername || 'Admin'}. Modified: ${result.modifiedCount}`);

            return res.status(200).json({
                success: true,
                message: `Successfully cleared coins to 0 for ${result.modifiedCount} users (Excluded/Protected ${list.length} accounts).`,
                modifiedCount: result.modifiedCount,
                excludedCount: list.length
            });
        } else {
            return res.status(400).json({
                success: false,
                message: 'Invalid mode. Please select "include", "exclude", or "all".'
            });
        }
    } catch (err) {
        console.error('❌ Error clearing user coins:', err);
        return res.status(500).json({
            success: false,
            message: err?.message || 'Failed to clear user coins.'
        });
    }
});

// API: CLEAR ALL USER DATA (PERMANENT DELETE / WIPE)
router.post('/api/admin/clear-all-user-data', adminAuth, checkPermission('appConfig'), async (req, res) => {
    try {
        await connectMongo();
        const { mode, identifiers } = req.body || {};

        const safeDelete = async (model, query) => {
            try {
                if (!model) return 0;
                const result = await model.deleteMany(query);
                return result.deletedCount || 0;
            } catch (e) {
                console.warn(`[ClearUserData Warning] Model cleanup error:`, e.message);
                return 0;
            }
        };

        // Load secondary models safely
        let PostbackErrorLogs, UserDailyChallenge, BattleHistory, BattleLeaderboard, BattleLeaderboardHistory, BattleMatch, BattleRoom, BattleSession, GamePlayLogs, PendingReadEarnToken, UsedReadEarnToken, BannerClickLogs;
        try { PostbackErrorLogs = require('../admin/models/postbackErrorLogs'); } catch (_) { }
        try { UserDailyChallenge = require('../admin/models/userDailyChallenge'); } catch (_) { }
        try { BattleHistory = require('../admin/models/battleHistory'); } catch (_) { try { BattleHistory = require('../battle-arena/models/battleHistory'); } catch (_) { } }
        try { BattleLeaderboard = require('../admin/models/battleLeaderboard'); } catch (_) { try { BattleLeaderboard = require('../battle-arena/models/battleLeaderboard'); } catch (_) { } }
        try { BattleLeaderboardHistory = require('../admin/models/battleLeaderboardHistory'); } catch (_) { try { BattleLeaderboardHistory = require('../battle-arena/models/battleLeaderboardHistory'); } catch (_) { } }
        try { BattleMatch = require('../admin/models/battleMatch'); } catch (_) { try { BattleMatch = require('../battle-arena/models/battleMatch'); } catch (_) { } }
        try { BattleRoom = require('../admin/models/battleRoom'); } catch (_) { try { BattleRoom = require('../battle-arena/models/battleRoom'); } catch (_) { } }
        try { BattleSession = require('../battle-arena/models/battleSession'); } catch (_) { }
        try { GamePlayLogs = require('../admin/models/gamePlayLogs'); } catch (_) { }
        try { PendingReadEarnToken = require('../admin/models/pendingReadEarnToken'); } catch (_) { }
        try { UsedReadEarnToken = require('../admin/models/usedReadEarnToken'); } catch (_) { }
        try { BannerClickLogs = require('../admin/models/bannerClickLogs'); } catch (_) { }

        if (mode === 'all') {
            const totalUsers = await User.countDocuments({});

            // Delete from all collections
            await Promise.all([
                User.deleteMany({}),
                safeDelete(RewardHistory, {}),
                safeDelete(RewardRecord, {}),
                safeDelete(PayoutHistory, {}),
                safeDelete(PayoutRecord, {}),
                safeDelete(BlockedHistory, {}),
                safeDelete(SuspiciousActivity, {}),
                safeDelete(ReadEarnLogs, {}),
                safeDelete(OfferwallRecord, {}),
                safeDelete(SupportRequest, {}),
                safeDelete(PromotionRequest, {}),
                safeDelete(Promoter, {}),
                safeDelete(PostbackLogs, {}),
                safeDelete(PostbackErrorLogs, {}),
                safeDelete(SuperOfferHistory, {}),
                safeDelete(ScreenshotProof, {}),
                safeDelete(UserDailyChallenge, {}),
                safeDelete(DailyEarningSummary, {}),
                safeDelete(Leaderboard, {}),
                safeDelete(BattleHistory, {}),
                safeDelete(BattleLeaderboard, {}),
                safeDelete(BattleLeaderboardHistory, {}),
                safeDelete(BattleSession, {}),
                safeDelete(GamePlayLogs, {}),
                safeDelete(PendingReadEarnToken, {}),
                safeDelete(UsedReadEarnToken, {}),
                safeDelete(BattleRoom, {}),
                safeDelete(BattleMatch, {}),
                safeDelete(BannerClickLogs, {}),
                safeDelete(TrackerClick, { attributedUserId: { $exists: true } })
            ]);

            // Clean giveaways
            try {
                await Giveaway.updateMany({}, {
                    $set: { joinedHistory: [], assignedRanks: [], winnerRanks: [] }
                });
            } catch (_) { }

            // Clean redis cache
            try {
                if (cacheService && cacheService.flushPattern) {
                    await cacheService.flushPattern('user_*');
                    await cacheService.flushPattern('so_user_*');
                }
            } catch (_) { }

            console.log(`[ADMIN WIPE DATA] Successfully wiped ALL user data (${totalUsers} accounts) by ${req.session?.adminUsername || 'Admin'}`);
            return res.status(200).json({
                success: true,
                message: `Successfully deleted all user accounts (${totalUsers} users) and completely wiped all associated activity, rewards, payouts, and gameplay records.`,
                deletedCount: totalUsers
            });

        } else if (mode === 'specific' || mode === 'include') {
            let list = [];
            if (typeof identifiers === 'string') {
                list = identifiers.split(/[\n,;]+/).map(s => s.trim()).filter(Boolean);
            } else if (Array.isArray(identifiers)) {
                list = identifiers.map(s => String(s).trim()).filter(Boolean);
            }

            if (!list.length) {
                return res.status(400).json({
                    success: false,
                    message: 'Please provide at least one valid Email or User ID to delete.'
                });
            }

            const emailListLower = list.map(e => e.toLowerCase());
            const userQuery = {
                $or: [
                    { email: { $in: emailListLower } },
                    { userId: { $in: list } },
                    { firebaseUid: { $in: list } },
                    { referralCode: { $in: list } }
                ]
            };

            const targetedUsers = await User.find(userQuery).select('userId email firebaseUid').lean();
            const userIds = Array.from(new Set([
                ...list,
                ...targetedUsers.map(u => u.userId).filter(Boolean),
                ...targetedUsers.map(u => u.firebaseUid).filter(Boolean)
            ]));
            const emails = Array.from(new Set([
                ...emailListLower,
                ...targetedUsers.map(u => u.email).filter(Boolean).map(e => e.toLowerCase())
            ]));

            const uidMatch = {
                $or: [
                    { userId: { $in: userIds } },
                    { userEmail: { $in: emails } },
                    { email: { $in: emails } }
                ]
            };

            await Promise.all([
                User.deleteMany(userQuery),
                safeDelete(RewardHistory, uidMatch),
                safeDelete(RewardRecord, uidMatch),
                safeDelete(PayoutHistory, uidMatch),
                safeDelete(PayoutRecord, uidMatch),
                safeDelete(BlockedHistory, uidMatch),
                safeDelete(SuspiciousActivity, uidMatch),
                safeDelete(ReadEarnLogs, { userId: { $in: userIds } }),
                safeDelete(OfferwallRecord, { userId: { $in: userIds } }),
                safeDelete(SupportRequest, uidMatch),
                safeDelete(PromotionRequest, uidMatch),
                safeDelete(Promoter, uidMatch),
                safeDelete(PostbackLogs, { userId: { $in: userIds } }),
                safeDelete(PostbackErrorLogs, { userId: { $in: userIds } }),
                safeDelete(SuperOfferHistory, uidMatch),
                safeDelete(ScreenshotProof, uidMatch),
                safeDelete(UserDailyChallenge, { userId: { $in: userIds } }),
                safeDelete(DailyEarningSummary, { userId: { $in: userIds } }),
                safeDelete(Leaderboard, { userId: { $in: userIds } }),
                safeDelete(BattleHistory, { userId: { $in: userIds } }),
                safeDelete(BattleLeaderboard, { userId: { $in: userIds } }),
                safeDelete(BattleLeaderboardHistory, { userId: { $in: userIds } }),
                safeDelete(BattleSession, { userId: { $in: userIds } }),
                safeDelete(GamePlayLogs, { userId: { $in: userIds } }),
                safeDelete(PendingReadEarnToken, { userId: { $in: userIds } }),
                safeDelete(UsedReadEarnToken, { userId: { $in: userIds } }),
                safeDelete(BannerClickLogs, { userId: { $in: userIds } }),
                safeDelete(BattleRoom, { "players.userId": { $in: userIds } }),
                safeDelete(BattleMatch, {
                    $or: [
                        { "player1.userId": { $in: userIds } },
                        { "player2.userId": { $in: userIds } },
                        { "players.userId": { $in: userIds } }
                    ]
                })
            ]);

            try {
                await Giveaway.updateMany({}, {
                    $pull: {
                        joinedHistory: { userId: { $in: userIds } },
                        assignedRanks: { userId: { $in: userIds } },
                        winnerRanks: { userId: { $in: userIds } }
                    }
                });
            } catch (_) { }

            try {
                if (cacheService && cacheService.del) {
                    for (const u of userIds) {
                        await cacheService.del('user_data_' + u);
                        await cacheService.del('so_user_' + u);
                    }
                    for (const e of emails) {
                        await cacheService.del('user_data_' + e);
                        await cacheService.del('so_user_' + e);
                    }
                }
            } catch (_) { }

            console.log(`[ADMIN WIPE DATA] (INCLUDE) Deleted ${targetedUsers.length} user accounts and all related data by ${req.session?.adminUsername || 'Admin'}`);
            return res.status(200).json({
                success: true,
                message: `Successfully deleted ${targetedUsers.length} user account(s) and wiped all related data (out of ${list.length} provided).`,
                deletedCount: targetedUsers.length,
                targetedCount: list.length
            });

        } else if (mode === 'exclude') {
            let list = [];
            if (typeof identifiers === 'string') {
                list = identifiers.split(/[\n,;]+/).map(s => s.trim()).filter(Boolean);
            } else if (Array.isArray(identifiers)) {
                list = identifiers.map(s => String(s).trim()).filter(Boolean);
            }

            if (!list.length) {
                return res.status(400).json({
                    success: false,
                    message: 'Please provide at least one Email or User ID to exclude (protect).'
                });
            }

            const emailListLower = list.map(e => e.toLowerCase());
            const protectedQuery = {
                $or: [
                    { email: { $in: emailListLower } },
                    { userId: { $in: list } },
                    { firebaseUid: { $in: list } },
                    { referralCode: { $in: list } }
                ]
            };

            const protectedUsers = await User.find(protectedQuery).select('userId email firebaseUid').lean();
            const protectedUserIds = Array.from(new Set([
                ...list,
                ...protectedUsers.map(u => u.userId).filter(Boolean),
                ...protectedUsers.map(u => u.firebaseUid).filter(Boolean)
            ]));
            const protectedEmails = Array.from(new Set([
                ...emailListLower,
                ...protectedUsers.map(u => u.email).filter(Boolean).map(e => e.toLowerCase())
            ]));

            const usersToDelete = await User.find({
                userId: { $nin: protectedUserIds },
                email: { $nin: protectedEmails }
            }).select('userId email firebaseUid').lean();

            const deleteUserIds = usersToDelete.map(u => u.userId).filter(Boolean);
            const deleteEmails = usersToDelete.map(u => u.email).filter(Boolean).map(e => e.toLowerCase());

            const uidMatch = {
                $or: [
                    { userId: { $in: deleteUserIds } },
                    { userEmail: { $in: deleteEmails } },
                    { email: { $in: deleteEmails } }
                ]
            };

            await Promise.all([
                User.deleteMany({ _id: { $in: usersToDelete.map(u => u._id) } }),
                safeDelete(RewardHistory, uidMatch),
                safeDelete(RewardRecord, uidMatch),
                safeDelete(PayoutHistory, uidMatch),
                safeDelete(PayoutRecord, uidMatch),
                safeDelete(BlockedHistory, uidMatch),
                safeDelete(SuspiciousActivity, uidMatch),
                safeDelete(ReadEarnLogs, { userId: { $in: deleteUserIds } }),
                safeDelete(OfferwallRecord, { userId: { $in: deleteUserIds } }),
                safeDelete(SupportRequest, uidMatch),
                safeDelete(PromotionRequest, uidMatch),
                safeDelete(Promoter, uidMatch),
                safeDelete(PostbackLogs, { userId: { $in: deleteUserIds } }),
                safeDelete(PostbackErrorLogs, { userId: { $in: deleteUserIds } }),
                safeDelete(SuperOfferHistory, uidMatch),
                safeDelete(ScreenshotProof, uidMatch),
                safeDelete(UserDailyChallenge, { userId: { $in: deleteUserIds } }),
                safeDelete(DailyEarningSummary, { userId: { $in: deleteUserIds } }),
                safeDelete(Leaderboard, { userId: { $in: deleteUserIds } }),
                safeDelete(BattleHistory, { userId: { $in: deleteUserIds } }),
                safeDelete(BattleLeaderboard, { userId: { $in: deleteUserIds } }),
                safeDelete(BattleLeaderboardHistory, { userId: { $in: deleteUserIds } }),
                safeDelete(BattleSession, { userId: { $in: deleteUserIds } }),
                safeDelete(GamePlayLogs, { userId: { $in: deleteUserIds } }),
                safeDelete(PendingReadEarnToken, { userId: { $in: deleteUserIds } }),
                safeDelete(UsedReadEarnToken, { userId: { $in: deleteUserIds } }),
                safeDelete(BannerClickLogs, { userId: { $in: deleteUserIds } }),
                safeDelete(BattleRoom, { "players.userId": { $in: deleteUserIds } }),
                safeDelete(BattleMatch, {
                    $or: [
                        { "player1.userId": { $in: deleteUserIds } },
                        { "player2.userId": { $in: deleteUserIds } },
                        { "players.userId": { $in: deleteUserIds } }
                    ]
                })
            ]);

            try {
                await Giveaway.updateMany({}, {
                    $pull: {
                        joinedHistory: { userId: { $in: deleteUserIds } },
                        assignedRanks: { userId: { $in: deleteUserIds } },
                        winnerRanks: { userId: { $in: deleteUserIds } }
                    }
                });
            } catch (_) { }

            try {
                if (cacheService && cacheService.del) {
                    for (const u of deleteUserIds) {
                        await cacheService.del('user_data_' + u);
                        await cacheService.del('so_user_' + u);
                    }
                    for (const e of deleteEmails) {
                        await cacheService.del('user_data_' + e);
                        await cacheService.del('so_user_' + e);
                    }
                }
            } catch (_) { }

            console.log(`[ADMIN WIPE DATA] (EXCLUDE) Deleted ${usersToDelete.length} user accounts (Protected ${protectedUsers.length}) by ${req.session?.adminUsername || 'Admin'}`);
            return res.status(200).json({
                success: true,
                message: `Successfully deleted ${usersToDelete.length} user accounts and wiped their data (Protected ${protectedUsers.length} accounts).`,
                deletedCount: usersToDelete.length,
                excludedCount: list.length
            });

        } else {
            return res.status(400).json({
                success: false,
                message: 'Invalid mode. Please select "include", "exclude", or "all".'
            });
        }

    } catch (err) {
        console.error('❌ Error in clear-all-user-data:', err);
        return res.status(500).json({
            success: false,
            message: err?.message || 'Failed to clear user data.'
        });
    }
});

// API: GET DATA OF USER FOR PAYOUT VALIDATION & USER LOOKUP
router.get('/get-user-data', adminAuth, checkPermission(
    'users',
    'payouts',
    'wallet',
    'dashboard',
    'userActivity',
    'unusualActivity',
    'rewardHistory',
    'superOfferHistory',
    'support',
    'taskPerformance',
    'myEarnings',
    'promoters',
    'dailyTasks',
    'watchEarn',
    'superOffer'
), async (req, res) => {
    try {
        const { userId, email, referCode, startDate, endDate } = req.query;
        const app = String(req.query?.app || '').trim();

        if (!userId && !email && !referCode) {
            return res.status(400).json({
                success: false,
                message: 'Provide one of: userId, email, referCode'
            });
        }

        // ------------------ DATE FILTERING ------------------
        let dateRange = null;
        if (startDate || endDate) {
            const start = startDate ? new Date(startDate) : null;
            const end = endDate ? new Date(endDate + 'T23:59:59.999Z') : null;
            if (start || end) {
                dateRange = { start, end };
            }
        }

        // ------------------ RESOLVE USER FROM MONGODB ------------------
        let user = null;
        const queryTerm = String(userId || email || referCode || '').trim();
        if (queryTerm) {
            const escaped = queryTerm.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
            const orQueries = [
                { userId: queryTerm },
                { userId: new RegExp(`^${escaped}$`, 'i') },
                { firebaseUid: queryTerm },
                { firebaseUid: new RegExp(`^${escaped}$`, 'i') },
                { email: queryTerm.toLowerCase() },
                { gmail: queryTerm.toLowerCase() },
                { gaid: queryTerm },
                { gaid: new RegExp(`^${escaped}$`, 'i') },
                { deviceId: queryTerm },
                { deviceId: new RegExp(`^${escaped}$`, 'i') },
                { physicalDeviceId: queryTerm },
                { physicalDeviceId: new RegExp(`^${escaped}$`, 'i') },
                { referralCode: queryTerm },
                { referralCode: queryTerm.toUpperCase() },
                { referCode: queryTerm },
                { referCode: queryTerm.toUpperCase() }
            ];
            if (mongoose.Types.ObjectId.isValid(queryTerm)) {
                orQueries.push({ _id: new mongoose.Types.ObjectId(queryTerm) });
            }
            user = await User.findOne({ $or: orQueries }).lean();
        }

        if (!user) {
            return res.status(404).json({
                success: false,
                message: 'User not found'
            });
        }

        const resolvedUserId = user.userId;
        const userData = user;

        // ------------------ BASIC USER DATA ------------------
        const userName = userData.displayName || userData.name || 'Unknown User';
        const photoUrl = userData.photoUrl || '';
        const coins = userData.coins || 0;
        const totalCoins = userData.totalCoins || 0;

        // ------------------ SUB COLLECTIONS ------------------
        const userRefCode = userData.referralCode || userData.referCode || '';
        const uidList = [resolvedUserId];
        if (userData.email) uidList.push(userData.email);
        if (userData.gmail) uidList.push(userData.gmail);
        if (userData.firebaseUid) uidList.push(userData.firebaseUid);

        const mongoUserQuery = {
            $or: [
                { userId: { $in: uidList } },
                { userId: resolvedUserId }
            ]
        };
        if (dateRange && (dateRange.start || dateRange.end)) {
            const dateC = {};
            if (dateRange.start) {
                dateC.$gte = dateRange.start instanceof Date ? dateRange.start : new Date(dateRange.start);
            }
            if (dateRange.end) {
                dateC.$lte = dateRange.end instanceof Date ? dateRange.end : new Date(dateRange.end);
            }
            mongoUserQuery.$and = [
                {
                    $or: [
                        { timestamp: dateC },
                        { createdAt: dateC }
                    ]
                }
            ];
        }

        const refKeys = [userRefCode, resolvedUserId, userData.userId].filter(Boolean);

        // Fetch complete referred users list and calculate stats (matched by userId, referralCode or appliedReferCode)
        const referredUsersList = refKeys.length > 0 ? await User.find({
            $or: [
                { referredBy: { $in: refKeys } },
                { appliedReferCode: { $in: refKeys } },
                { 'upline.0': { $in: refKeys } }
            ]
        }).sort({ createdAt: -1 }).lean() : [];

        const totalReferredUsers = referredUsersList.length;
        const totalReferralCoins = referredUsersList.reduce((sum, u) => sum + (Number(u.coins) || 0), 0);

        const inviteHistory = referredUsersList.map(u => ({
            email: u.email || '',
            referredEmail: u.email || '',
            userId: u.userId,
            name: u.displayName || u.name || '',
            level: 1,
            coins: u.coins || 0,
            firstLogin: toIsoDate(u.createdAt),
            timestamp: toIsoDate(u.createdAt),
        }));

        // Helper to extract referral code from installReferrer if present
        function extractReferCodeFromRaw(raw) {
            if (!raw || typeof raw !== 'string') return '';
            const clean = raw.trim();
            if (!clean) return '';
            try {
                if (clean.includes('=')) {
                    const params = new URLSearchParams(clean.replace(/^[?#]/, ''));
                    const code = params.get('referrer') ||
                        params.get('refercode') ||
                        params.get('refer_code') ||
                        params.get('referral') ||
                        params.get('ref') ||
                        params.get('utm_content') ||
                        params.get('sub1') ||
                        '';
                    if (code && code.trim()) return code.trim();
                }
                if (!clean.includes('&') && !clean.includes('=') && clean.length <= 30) {
                    return clean;
                }
            } catch (_) {}
            return '';
        }

        // Resolve Referrer Name & Code for this user (supports joined user accounts, direct codes, applied codes, and install referrers)
        let rawRefCode = String(userData.referredBy || userData.appliedReferCode || userData.publisherRef || (userData.upline && userData.upline[0]) || '').trim();
        if ((!rawRefCode || rawRefCode === 'None' || rawRefCode === 'none' || rawRefCode === 'Google Ads') && userData.installReferrer) {
            rawRefCode = extractReferCodeFromRaw(userData.installReferrer);
        }

        // If rawRefCode was saved as 'Google Ads', do NOT treat it as a referral code
        if (rawRefCode === 'Google Ads' || rawRefCode === 'googleads') {
            rawRefCode = String(userData.appliedReferCode || '').trim();
            if (rawRefCode === 'Google Ads') rawRefCode = '';
        }

        let referrerDisplay = 'None';
        if (rawRefCode && rawRefCode !== 'None' && rawRefCode !== 'none' && rawRefCode !== 'null' && rawRefCode !== '-') {
            try {
                const escapedRefKey = rawRefCode.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
                const refUserDoc = await User.findOne({
                    $or: [
                        { userId: rawRefCode },
                        { referralCode: rawRefCode },
                        { referralCode: new RegExp('^' + escapedRefKey + '$', 'i') }
                    ]
                }).select('displayName name referralCode email').lean();

                if (refUserDoc) {
                    const rName = refUserDoc.displayName || refUserDoc.name || refUserDoc.email || 'User';
                    const rCode = refUserDoc.referralCode || rawRefCode;
                    referrerDisplay = `${rName} (${rCode})`;
                } else {
                    // Direct / external / promoter / custom referral code!
                    referrerDisplay = `${rawRefCode} (Direct Code)`;
                }

                // If user had no referredBy saved in DB, auto-persist the resolved code for consistency
                if (!userData.referredBy && rawRefCode) {
                    User.updateOne({ _id: userData._id }, {
                        $set: {
                            referredBy: rawRefCode,
                            appliedReferCode: userData.appliedReferCode || rawRefCode,
                            referred: true
                        }
                    }).catch(e => console.error('Error auto-syncing referredBy on user activity read:', e));
                }
            } catch (_) {
                referrerDisplay = `${rawRefCode} (Direct Code)`;
            }
        }

        const PayoutRecord = require('../admin/models/payoutRecord');

        const payoutUserFilter = {
            $or: [
                { userId: { $in: uidList } },
                { email: { $in: uidList } }
            ]
        };

        const payoutQuery = { ...payoutUserFilter };
        if (dateRange && (dateRange.start || dateRange.end)) {
            payoutQuery.timestamp = {};
            if (dateRange.start) payoutQuery.timestamp.$gte = dateRange.start;
            if (dateRange.end) payoutQuery.timestamp.$lte = dateRange.end;
        }

        const [payoutRecordsRaw, payoutHistoriesRaw, rewardsMongo, superOffersMongo] = await Promise.all([
            PayoutRecord.find(payoutQuery).sort({ timestamp: -1, createdAt: -1 }).lean().catch(() => []),
            PayoutHistory.find(payoutQuery).sort({ timestamp: -1, createdAt: -1 }).lean().catch(() => []),
            RewardHistory.find(mongoUserQuery).sort({ timestamp: -1, createdAt: -1 }).lean().catch(() => []),
            SuperOfferHistory.find({ $or: [{ userId: { $in: uidList } }, { userEmail: { $in: uidList } }] }).sort({ completedAt: -1, createdAt: -1 }).lean().catch(() => [])
        ]);

        const superOfferList = superOffersMongo || [];
        const superOfferHistory = superOfferList;

        // Merge payouts from PayoutRecord and PayoutHistory, deduplicating by orderId
        const payoutMap = new Map();
        for (const p of (payoutRecordsRaw || [])) {
            const key = p.orderId || String(p._id);
            payoutMap.set(key, p);
        }
        for (const p of (payoutHistoriesRaw || [])) {
            const key = p.orderId || String(p._id);
            if (!payoutMap.has(key)) {
                payoutMap.set(key, p);
            }
        }
        const payoutsMongo = Array.from(payoutMap.values()).sort((a, b) => new Date(b.timestamp || b.createdAt || 0) - new Date(a.timestamp || a.createdAt || 0));

        // Calculate payout metrics (Success, Pending, Failed)
        const isSuccessStatus = (s) => {
            const str = String(s || '').trim().toLowerCase();
            return str.includes('success') || str.includes('paid') || str.includes('completed') || str.includes('approved');
        };
        const isPendingStatus = (s) => {
            const str = String(s || '').trim().toLowerCase();
            return str.includes('pending') || str.includes('progress') || str.includes('process') || str.includes('queue') || str.includes('submit') || str.includes('created');
        };
        const isFailedStatus = (s) => {
            const str = String(s || '').trim().toLowerCase();
            return str.includes('fail') || str.includes('reject') || str.includes('cancel') || str.includes('decline');
        };

        const successfulPayouts = payoutsMongo.filter(p => isSuccessStatus(p.status));
        const totalSuccessRedeemCount = successfulPayouts.length;
        const totalSuccessRedeemCoins = successfulPayouts.reduce((acc, p) => acc + (Number(p.coins) || 0), 0);
        const totalSuccessRedeemAmount = successfulPayouts.reduce((acc, p) => acc + (Number(p.amount) || 0), 0);

        const pendingPayouts = payoutsMongo.filter(p => isPendingStatus(p.status));
        const totalPendingRedeemCount = pendingPayouts.length;
        const totalPendingRedeemCoins = pendingPayouts.reduce((acc, p) => acc + (Number(p.coins) || 0), 0);
        const totalPendingRedeemAmount = pendingPayouts.reduce((acc, p) => acc + (Number(p.amount) || 0), 0);

        const failedPayouts = payoutsMongo.filter(p => isFailedStatus(p.status));
        const totalFailedRedeemCount = failedPayouts.length;
        const totalFailedRedeemCoins = failedPayouts.reduce((acc, p) => acc + (Number(p.coins) || 0), 0);
        const totalFailedRedeemAmount = failedPayouts.reduce((acc, p) => acc + (Number(p.amount) || 0), 0);

        const referralStats = {
            referralCode: userRefCode,
            referred: referrerDisplay,
            referredBy: referrerDisplay,
            totalReferredUsers: totalReferredUsers,
            totalCount: totalReferredUsers,
            totalCoins: totalReferralCoins,
            level1Count: totalReferredUsers,
            level1Coins: totalReferralCoins,
            level2Count: 0,
            level2Coins: 0,
            level3Count: 0,
            level3Coins: 0,
            inviteHistory: inviteHistory,
        };

        const payoutHistory = payoutsMongo.map(data => {
            const coins = Number(data.coins) || 0;
            const amount = Number(data.amount) || 0;
            const status = data.status || 'unknown';
            const symbol = String(data.symbol || '₹');

            return {
                id: data._id ? String(data._id) : '',
                orderId: data.orderId || data.txnId || '',
                coins,
                amount,
                symbol,
                status,
                methodName: data.methodName || 'unknown',
                methodDetails: data.methodDetails || {},
                txnId: data.txnId || '',
                redeemCode: data.redeemCode || '',
                redeemUrl: data.redeemUrl || '',
                message: data.message || '',
                timestamp: toIsoDate(data.timestamp || data.createdAt),
                processTimestamp: toIsoDate(data.processTimestamp),
            };
        });

        const dailyTaskHistory = [];
        const taskHistory = [];
        const gameHistory = [];
        const rewardHistoryList = [];

        // All-time earnings from MongoDB
        const allEarningsMap = {};

        // Today's earnings variables
        const now = new Date();
        const istOffset = 5.5 * 60 * 60 * 1000;
        const todayStart = new Date(now);
        todayStart.setHours(0, 0, 0, 0);

        const isToday = (ts) => {
            if (!ts) return false;
            const date = ts instanceof Date ? ts : new Date(ts);
            return new Date(date.getTime() + istOffset) >= todayStart;
        };

        let todayRewardCoins = 0;
        let todayRewardGems = 0;
        const todayEarnings = [];

        for (const data of rewardsMongo) {
            const itemDate = data.timestamp || data.createdAt || data.updatedAt || new Date();
            const timestamp = toIsoDate(itemDate);
            const provider = String(data.provider || 'unknown').trim();
            let offerId = String(data.offerId || '').trim();
            const coins = Number(data.coins) || 0;
            const gems = Number(data.gems) || 0;
            const isGem = (data.rewardType === 'gem' && coins === 0) || (coins === 0 && gems !== 0) || (coins === 0 && (/gems?/i.test(provider) || /unlock/i.test(provider)));
            const rewardType = isGem ? 'gem' : String(data.rewardType || 'coin').trim();
            const effectiveCoins = isGem ? 0 : coins;

            const isItemToday = isToday(itemDate);

            // Match Super Offer app name
            let superOfferAppName = '';
            if (provider.toLowerCase().includes('super offer')) {
                const isUnlock = provider.toLowerCase().includes('unlock');
                if (data.appName && data.appName !== 'Super Offer' && data.appName !== 'gamedost' && data.appName !== 'game dost' && data.appName !== 'earngamer2' && data.appName !== 'earn gamer 2') {
                    superOfferAppName = data.appName;
                } else {
                    let matchedSo = null;
                    if (isUnlock) {
                        const unlockTs = new Date(itemDate).getTime();
                        matchedSo = superOfferList
                            .filter(s => s.appName && s.appName !== 'gamedost' && s.appName !== 'game dost' && s.appName !== 'earngamer2' && s.appName !== 'earn gamer 2' && s.appName !== 'Super Offer')
                            .filter(s => {
                                const sTs = new Date(s.installedAt || s.createdAt).getTime();
                                return sTs >= (unlockTs - 300000); // after unlock (with 5 min leeway)
                            })
                            .sort((a, b) => {
                                const tA = new Date(a.installedAt || a.createdAt).getTime();
                                const tB = new Date(b.installedAt || b.createdAt).getTime();
                                return tA - tB; // earliest install after unlock
                            })[0];
                    } else {
                        matchedSo = superOfferList.find(s =>
                            Math.abs(new Date(s.completedAt || s.createdAt).getTime() - new Date(itemDate).getTime()) < 180000
                        );
                    }
                    if (matchedSo && matchedSo.appName) {
                        superOfferAppName = matchedSo.appName;
                    } else if (isUnlock) {
                        superOfferAppName = '';
                    } else {
                        superOfferAppName = (data.appName && data.appName !== 'gamedost' && data.appName !== 'game dost' && data.appName !== 'earngamer2' && data.appName !== 'earn gamer 2') ? data.appName : 'Super Offer';
                    }
                }
            }

            const recordAllEarning = (label, extra = {}) => {
                if (!allEarningsMap[label]) {
                    allEarningsMap[label] = { name: label, coins: 0, gems: 0, isGem, rewardType: isGem ? 'gem' : 'coin', items: [] };
                }
                if (isGem) {
                    allEarningsMap[label].gems += gems;
                    allEarningsMap[label].isGem = true;
                } else {
                    allEarningsMap[label].coins += effectiveCoins;
                    if (gems !== 0) allEarningsMap[label].gems += gems;
                    allEarningsMap[label].isGem = false;
                }
                allEarningsMap[label].items.push({
                    coins: effectiveCoins,
                    gems,
                    isGem,
                    rewardType,
                    timestamp,
                    orderId: data.orderId || data.transId,
                    ...extra
                });
            };

            const recordTodayEarning = (type, extra = {}) => {
                if (!isItemToday) return;
                if (isGem) {
                    todayRewardGems += gems;
                } else {
                    todayRewardCoins += effectiveCoins;
                }
                todayEarnings.push({
                    type,
                    coins: effectiveCoins,
                    gems,
                    isGem,
                    rewardType,
                    timestamp,
                    ...extra
                });
            };

            const isDailyTask = provider === 'DailyTask' || provider === 'Daily Tasks' || /^daily[\s_-]?task/i.test(provider);
            const isSuperOffer = provider.toLowerCase().includes('super offer') || /super[\s_-]?offer/i.test(provider);
            const isPlayGame = provider === 'PlayGames' || /^play[\s_-]?game/i.test(provider) || provider.toLowerCase() === 'game';
            const isTask = /^task/i.test(provider) || /offerwall/i.test(provider) || ['cpx', 'wannads', 'pubscale', 'timewall', 'bitlabs'].includes(provider.toLowerCase());

            if (isDailyTask) {
                const exactTaskLabel = offerId || ((provider && !/^daily[\s_-]?tasks?$/i.test(provider)) ? provider : '') || data.reason || 'Daily Task';
                dailyTaskHistory.push({
                    id: data._id ? data._id.toString() : '',
                    taskId: exactTaskLabel,
                    coins: effectiveCoins,
                    timestamp
                });
                const label = `Daily Task: ${exactTaskLabel}`;
                recordAllEarning(label, { taskId: exactTaskLabel });
                recordTodayEarning('daily_task', { taskId: exactTaskLabel, label });
            } else if (isSuperOffer) {
                const isApiCredit = /^CBK_|^txn_credit_/i.test(String(data.orderId || data.transId || '')) || (Boolean(data.reason) && data.reason !== 'Coins Credited' && provider !== 'Super Offer');
                if (isApiCredit) {
                    const exactName = (provider && provider !== 'Coins Credited') ? provider : (data.reason || offerId || 'Super Offer');
                    rewardHistoryList.push({
                        id: data._id ? data._id.toString() : '',
                        coins: effectiveCoins,
                        gems,
                        isGem,
                        rewardType,
                        provider: exactName,
                        reason: data.reason || '',
                        offerId: offerId || exactName,
                        taskName: exactName,
                        isApiIntegration: true,
                        timestamp,
                        orderId: data.orderId || data.transId || ''
                    });
                    recordAllEarning(exactName, { offerId: offerId || exactName, provider: exactName, taskName: exactName });
                    recordTodayEarning('super_offer', { provider: exactName, offerId: offerId || exactName, taskName: exactName, label: exactName });
                } else {
                    const isUnlock = provider.toLowerCase().includes('unlock');
                    let soTitle = '';
                    if (isUnlock) {
                        soTitle = superOfferAppName ? `Super Offer: ${superOfferAppName}` : 'Super Offer Unlock';
                    } else {
                        soTitle = superOfferAppName ? `Super Offer: ${superOfferAppName}` : 'Super Offer';
                    }
                    rewardHistoryList.push({
                        id: data._id ? data._id.toString() : '',
                        coins: effectiveCoins,
                        gems,
                        isGem,
                        rewardType,
                        provider: isUnlock ? 'Super Offer Unlock' : 'Super Offer',
                        offerId: superOfferAppName || (isUnlock ? 'Super Offer Unlock' : 'Super Offer'),
                        taskName: soTitle,
                        timestamp,
                        orderId: data.orderId || data.transId
                    });
                    recordAllEarning(soTitle, { offerId: superOfferAppName, appName: superOfferAppName, taskName: soTitle });
                    recordTodayEarning('super_offer', { provider: isUnlock ? 'Super Offer Unlock' : 'Super Offer', offerId: superOfferAppName, taskName: soTitle, label: soTitle });
                }
            } else if (isPlayGame) {
                gameHistory.push({
                    id: data._id ? data._id.toString() : '',
                    gameId: offerId || 'Game',
                    coins: effectiveCoins,
                    timestamp
                });
                const label = `Game: ${offerId || 'Game'}`;
                recordAllEarning(label, { gameId: offerId || 'Game' });
                recordTodayEarning('game', { gameId: offerId || 'Game', label });
            } else if (isTask) {
                const exactTaskName = offerId || provider || data.reason || 'Task';
                taskHistory.push({
                    id: data._id ? data._id.toString() : '',
                    taskId: exactTaskName,
                    coins: effectiveCoins,
                    timestamp
                });
                const label = `Task: ${exactTaskName}`;
                recordAllEarning(label, { taskId: exactTaskName });
                recordTodayEarning('task', { taskId: exactTaskName, label });
            } else {
                const displayProvider = (provider && provider !== 'Coins Credited')
                    ? provider
                    : (data.reason && data.reason !== 'Coins Credited' ? data.reason : (offerId || provider || 'Reward'));
                rewardHistoryList.push({
                    id: data._id ? data._id.toString() : '',
                    coins: effectiveCoins,
                    gems,
                    rewardType,
                    provider: displayProvider,
                    reason: data.reason || '',
                    offerId,
                    orderId: data.orderId || data.transId || '',
                    timestamp
                });
                recordAllEarning(displayProvider, { provider: displayProvider, offerId });
                recordTodayEarning(isGem ? 'gem' : 'reward', { provider: displayProvider, offerId, label: displayProvider });
            }
        }

        // Also ensure any completed Super Offers in superOfferList with coins awarded are represented in allEarnings
        for (const so of superOfferList) {
            const soCoins = Number(so.rewardCoins || so.coinsEarned || so.coins) || 0;
            const soAppName = so.appName || so.name || '';
            if (soAppName && soCoins > 0 && so.status === 'completed') {
                const soTitle = `Super Offer: ${soAppName}`;
                if (!allEarningsMap[soTitle]) {
                    allEarningsMap[soTitle] = {
                        name: soTitle,
                        coins: soCoins,
                        gems: 0,
                        isGem: false,
                        rewardType: 'coin',
                        items: [{
                            coins: soCoins,
                            gems: 0,
                            isGem: false,
                            rewardType: 'coin',
                            timestamp: toIsoDate(so.completedAt || so.createdAt),
                            orderId: so.superOfferId || so.offerId || '',
                            offerId: soAppName,
                            appName: soAppName,
                            taskName: soTitle
                        }]
                    };
                }
            }
        }

        const allEarnings = Object.entries(allEarningsMap).map(([name, val]) => ({
            name,
            coins: val.coins || 0,
            gems: val.gems || 0,
            isGem: val.coins > 0 ? false : !!val.isGem,
            rewardType: val.coins > 0 ? 'coin' : (val.isGem ? 'gem' : 'coin'),
            items: (val.items || []).sort((a, b) => new Date(b.timestamp || 0) - new Date(a.timestamp || 0))
        }));

        const conversionRate = await getAppConversionRate();
        const istNow = new Date(now.getTime() + istOffset);

        // ------------------ DAILY CHALLENGE DATA ------------------
        let dailyChallenge = {
            config: null,
            today: null,
            history: []
        };
        try {
            const DailyChallengeConfig = require('../admin/models/dailyChallengeConfig');
            const UserDailyChallenge = require('../admin/models/userDailyChallenge');
            const todayDateStr = istNow.toISOString().split('T')[0];

            const [dcConfig, dcToday, dcHistory] = await Promise.all([
                DailyChallengeConfig.findOne({ key: 'dailyChallengeConfig' }).lean(),
                UserDailyChallenge.findOne({ userId: resolvedUserId, dateStr: todayDateStr }).lean(),
                UserDailyChallenge.find({ userId: resolvedUserId }).sort({ dateStr: -1 }).limit(7).lean()
            ]);

            dailyChallenge = {
                todayDateStr,
                config: dcConfig,
                today: dcToday,
                history: dcHistory
            };
        } catch (dcErr) {
            console.error('⚠️ Error fetching Daily Challenge for user-activity:', dcErr);
        }

        const todayIstDateStr = istNow.toISOString().split('T')[0];
        let effectiveSuperOfferClaimsToday = (userData.superOfferClaimsToday !== undefined && userData.superOfferClaimsToday !== null)
            ? (Number(userData.superOfferClaimsToday) || 0)
            : 0;

        let globalGapMinutes = 60;
        let globalGemsRequired = 0;
        let globalDailyMaxPayout = 0;
        let redeemCheckConfig = { enabled: false, rules: [] };
        try {
            const AppData = require('../admin/models/appData');
            const appDataDoc = (await AppData.findOne({ key: 'appData' }).lean()) || (await AppData.findOne({}).lean());
            const rawConfig = appDataDoc?.config || appDataDoc || {};
            globalDailyMaxPayout = Number(rawConfig.dailyMaxPayout !== undefined ? rawConfig.dailyMaxPayout : (appDataDoc?.dailyMaxPayout !== undefined ? appDataDoc.dailyMaxPayout : 0));
            const superOfferConfig = rawConfig.superOfferConfig || appDataDoc?.superOfferConfig || {};
            globalGapMinutes = Number(superOfferConfig.gapMinutes || superOfferConfig.hoursGap) || 60;
            const parsedGems = parseInt(superOfferConfig.gemsRequired, 10);
            if (!isNaN(parsedGems)) {
                globalGemsRequired = parsedGems;
            }
            if (rawConfig.redeemCheck && typeof rawConfig.redeemCheck === 'object') {
                redeemCheckConfig = rawConfig.redeemCheck;
            }
        } catch (_) { }

        // Build Redeem Check & App Task Preset progress summary for today (IST)
        let redeemCheckStatus = { enabled: false, todayDateStr: todayIstDateStr, items: [] };
        try {
            const { computeRedeemTaskCounts } = require('./modules/payoutRoutes');
            const presetDefs = [
                { taskKey: 'super_offer', taskName: 'Super Offer' },
                { taskKey: 'daily_challenge', taskName: 'Daily Challenge / Daily Task' },
                { taskKey: 'battle_arena', taskName: 'Battle Arena (Matches)' },
                { taskKey: 'read_and_earn', taskName: 'Read & Earn' },
                { taskKey: 'watch_earn', taskName: 'Watch & Earn' },
                { taskKey: 'play_games', taskName: 'Play Games' },
                { taskKey: 'arrow_wave', taskName: 'Arrow Wave' },
                { taskKey: 'giveaway', taskName: 'Giveaway Entry' },
                { taskKey: 'offerwall', taskName: 'Offerwall Task' },
                { taskKey: 'survey', taskName: 'Surveys' },
                { taskKey: 'daily_checkin', taskName: 'Daily Check-in' }
            ];
            const rulesList = Array.isArray(redeemCheckConfig.rules) ? redeemCheckConfig.rules : [];
            const rulesMap = new Map();
            const mergedDefs = [...presetDefs];
            for (const r of rulesList) {
                if (!r || !r.taskKey) continue;
                const k = String(r.taskKey).trim().toLowerCase();
                rulesMap.set(k, r);
                if (!mergedDefs.some(d => d.taskKey === k)) {
                    mergedDefs.push({ taskKey: k, taskName: r.taskName || k });
                }
            }
            const { counts, dailyChallengeClaimed } = await computeRedeemTaskCounts(
                resolvedUserId,
                userData,
                mergedDefs.map(d => d.taskKey),
                { todayIstDateStr }
            );
            redeemCheckStatus = {
                enabled: Boolean(redeemCheckConfig.enabled === true || redeemCheckConfig.enabled === 'true'),
                todayDateStr: todayIstDateStr,
                dailyChallengeClaimed,
                items: mergedDefs.map(d => {
                    const rule = rulesMap.get(d.taskKey);
                    const ruleEnabled = Boolean(rule && (rule.enabled === true || rule.enabled === 'true'));
                    const minCount = rule ? Math.max(1, Number(rule.minCount) || 1) : 1;
                    let currentCount = counts[d.taskKey] || 0;
                    if ((d.taskKey === 'daily_challenge' || d.taskKey === 'daily_task') && dailyChallengeClaimed) {
                        currentCount = Math.max(currentCount, minCount);
                    }
                    return {
                        taskKey: d.taskKey,
                        taskName: (rule && rule.taskName) || d.taskName,
                        currentCount,
                        minCount,
                        ruleEnabled
                    };
                })
            };
        } catch (rcErr) {
            console.error('⚠️ Error building redeemCheckStatus for user-activity:', rcErr);
        }

        // 📅 Per-user today's withdraw count (auto-resets on new IST date) & today's activity summary
        const startOfDayIstUtc = new Date(Date.UTC(istNow.getUTCFullYear(), istNow.getUTCMonth(), istNow.getUTCDate()) - istOffset);
        const nonFailedTodayPayouts = (payoutHistory || []).filter(p => {
            const st = String(p.status || '').toLowerCase();
            if (st === 'failed' || st === 'rejected' || st === 'cancelled') return false;
            const ts = new Date(p.timestamp || p.createdAt || 0);
            return !isNaN(ts.getTime()) && ts >= startOfDayIstUtc;
        }).length;
        const todayWithdrawCount = (userData.dailyWithdrawDateStr === todayIstDateStr)
            ? (Number(userData.dailyWithdrawCount) || 0)
            : nonFailedTodayPayouts;
        const todayWithdrawRemaining = Math.max(0, globalDailyMaxPayout - todayWithdrawCount);
        const todayCoinsEarned = (todayEarnings || []).reduce((acc, item) => acc + (Number(item.coins) || 0), 0);
        const todayTasksCount = (todayEarnings || []).length;

        // ------------------ RESPONSE ------------------
        return res.json({
            success: true,
            conversionRate,
            dailyChallenge,
            redeemCheckStatus,
            user: {
                // Basic info
                userId: resolvedUserId,
                name: userData.displayName || userData.name || userName,
                userName: userData.displayName || userName,
                photoUrl,
                email: userData.email || '',

                // Wallet & earnings
                coins,
                totalCoins,
                gems: userData.gems || 0,
                dailyGems: userData.dailyGems || 0,

                // Referral
                referralCode: userData.referralCode || userData.referCode || '',
                referred: userData.referred || '',

                // Status
                blocked: !!userData.isBlocked || !!userData.blocked,
                payoutBlocked: !!userData.payoutBlocked,
                payoutBlockReason: userData.payoutBlockReason || '',
                accountDeleted: !!userData.account_deleted || !!userData.accountDeleted,

                // Security & Device Info
                deviceId: userData.deviceId || '',
                deviceModel: userData.deviceModel || '',
                osVersion: userData.osVersion || '',
                appVersion: userData.appVersion || '',
                isRooted: !!userData.isRooted,
                isEmulator: !!userData.isEmulator,
                isVpnActive: !!userData.isVpnActive,
                isDeveloperOptions: !!userData.isDeveloperOptions || !!userData.isDevModeEnabled,
                isMockLocation: !!userData.isMockLocation,
                gaid: userData.gaid || userData.GAID || '',
                ipAddress: userData.ipAddress || '',
                isGuest: !!userData.isGuest,

                // User profile
                mobileNo: userData.mobileNo || '',
                country: userData.countryCode || userData.country || '',
                source: userData.source || '',
                referredBy: referrerDisplay,
                referred: !!userData.referred,
                appliedReferCode: userData.appliedReferCode || '',
                installReferrer: userData.installReferrer || '',
                acquisitionSource: userData.acquisitionSource || '',
                isGoogleAds: !!userData.isGoogleAds,

                // Gamification
                streak: userData.streak || 0,
                streakClaimed: !!userData.streakClaimed,
                socialFollowed: userData.socialFollowed || 0,

                // Super Offer & Game Assignment
                superOfferAssignType: userData.superOfferAssignType || 'hours',
                superOfferLimit: userData.superOfferLimit !== undefined && userData.superOfferLimit !== null ? userData.superOfferLimit : 10,
                superOfferGemsRequired: userData.superOfferGemsRequired !== undefined && userData.superOfferGemsRequired !== null ? Number(userData.superOfferGemsRequired) : (globalGemsRequired || 0),
                superOfferGapMinutes: userData.superOfferGapMinutes !== undefined && userData.superOfferGapMinutes !== null ? Number(userData.superOfferGapMinutes) : globalGapMinutes,
                isSuperOfferUnlocked: !!userData.isSuperOfferUnlocked,
                superOfferUnlockedAt: toIsoDate(userData.superOfferUnlockedAt),
                superOfferUnlockedMethod: userData.isSuperOfferUnlocked ? (userData.superOfferUnlockedMethod || (await snapshotService.getActiveSnapshot(String(userData.userId || '')))?.activeMethod || null) : null,
                gameDailyLimit: userData.gameDailyLimit !== undefined && userData.gameDailyLimit !== null ? userData.gameDailyLimit : 10,
                gameClaimsToday: userData.gameClaimsToday !== undefined && userData.gameClaimsToday !== null ? userData.gameClaimsToday : 0,
                superOfferGameInstallTriggerAt: userData.superOfferGameInstallTriggerAt || 2,
                superOfferClaimsToday: effectiveSuperOfferClaimsToday,
                completedSuperOffers: Number(userData.completedSuperOffers) || effectiveSuperOfferClaimsToday,
                superOfferAssignedAt: toIsoDate(userData.superOfferAssignedAt || userData.updatedAt || userData.lastActiveAt || userData.createdAt),
                gameAssignedAt: toIsoDate(userData.gameAssignedAt || userData.superOfferAssignedAt || userData.createdAt),
                battleInstallTaskNumber: userData.battleInstallTaskNumber !== undefined && userData.battleInstallTaskNumber !== null ? userData.battleInstallTaskNumber : 0,
                battleInstallTaskCompletedToday: !!userData.battleInstallTaskCompletedToday,
                battleInstallTaskAssignedDate: toIsoDate(userData.battleInstallTaskAssignedDate || userData.createdAt),
                freeBattlesJoinedToday: userData.freeBattlesJoinedToday !== undefined && userData.freeBattlesJoinedToday !== null ? userData.freeBattlesJoinedToday : 0,
                battleDailyLimit: userData.battleDailyLimit !== undefined && userData.battleDailyLimit !== null ? userData.battleDailyLimit : 0,
                updatedAt: toIsoDate(userData.updatedAt || userData.lastActiveAt || userData.createdAt),
                createdAt: toIsoDate(userData.createdAt),
                // Success Redeems metrics
                totalSuccessRedeemCount,
                totalSuccessRedeemAmount,
                totalSuccessRedeemCoins,

                // Pending Redeems metrics
                totalPendingRedeemCount,
                totalPendingRedeemAmount,
                totalPendingRedeemCoins,

                // Failed Redeems metrics
                totalFailedRedeemCount,
                totalFailedRedeemAmount,
                totalFailedRedeemCoins,

                // Timestamps
                firstLogin: toIsoDate(userData.createdAt || userData.firstLogin),
                lastLogin: toIsoDate(userData.lastActiveAt || userData.lastLogin),

                // Daily Withdraw Limit & Today's Activity (IST)
                globalDailyMaxPayout,
                todayWithdrawCount,
                todayWithdrawRemaining,
                todayWithdrawDateStr: todayIstDateStr,
                todayCoinsEarned,
                todayTasksCount,
            },
            todayActivity: {
                dateStr: todayIstDateStr,
                globalDailyMaxPayout,
                todayWithdrawCount,
                todayWithdrawRemaining,
                todayCoinsEarned,
                todayTasksCount,
                superOfferClaimsToday: effectiveSuperOfferClaimsToday,
                gameClaimsToday: userData.gameClaimsToday || 0,
            },
            totalSuccessRedeems: {
                count: totalSuccessRedeemCount,
                amount: totalSuccessRedeemAmount,
                coins: totalSuccessRedeemCoins,
            },
            totalPendingRedeems: {
                count: totalPendingRedeemCount,
                amount: totalPendingRedeemAmount,
                coins: totalPendingRedeemCoins,
            },
            totalFailedRedeems: {
                count: totalFailedRedeemCount,
                amount: totalFailedRedeemAmount,
                coins: totalFailedRedeemCoins,
            },
            referralStats,
            payoutHistory,
            rewardHistory: rewardHistoryList,
            superOfferHistory: superOfferHistory || [],
            dailyTaskHistory,
            taskHistory,
            gameHistory,
            allEarnings,
            todayEarnings: {
                totalCoins: todayRewardCoins,
                totalGems: todayRewardGems,
                items: todayEarnings,
            },
        });
    } catch (err) {
        console.error('🔥 Error fetching user data:', err);
        return res.status(500).json({
            success: false,
            message: 'Internal Server Error'
        });
    }
});

// PROMOTERS PAGE RENDER
router.get('/promoters', adminAuth, checkPermission('promoters', 'users'), async (req, res) => {
    try {
        const { name, email } = req.admin;
        const firebaseServices = req.firebaseServices;

        res.render('promoters/manage', {
            name,
            email,
            photo: name.split(' ').map(part => part[0]).join('').toUpperCase(),
            firebaseServices,
            activePage: 'promoters',
        });
    } catch (err) {
        console.error('🔥 Error rendering promoters page:', err);
        res.status(500).send('Internal Server Error');
    }
});

// API: GET LIST OF ALL PROMOTERS (with optional date filtering)
router.get('/api/promoters/list', adminAuth, checkPermission('promoters', 'users'), async (req, res) => {
    try {
        const { app, startDate, endDate } = req.query;
        if (!app) {
            return res.status(400).json({ success: false, message: 'App is required' });
        }

        await connectMongo();
        const mongoQuery = { app };
        if (startDate || endDate) {
            mongoQuery.promoDate = {};
            if (startDate) mongoQuery.promoDate.$gte = new Date(startDate);
            if (endDate) mongoQuery.promoDate.$lte = new Date(endDate + 'T23:59:59.999Z');
        }

        const mongoPromoters = await Promoter.find(mongoQuery).sort({ promoDate: -1 });

        // Resolve user info from MongoDB in batch
        const userIds = [...new Set(mongoPromoters.map(p => p.userId))];
        const usersMap = new Map();

        if (userIds.length > 0) {
            const users = await User.find({ userId: { $in: userIds } }).lean();
            users.forEach(u => {
                usersMap.set(u.userId, u);
            });
        }

        // Build list of all promoter search keys (userId, referralCode, referCode)
        const promoterKeys = [];
        usersMap.forEach((u, uid) => {
            if (uid) promoterKeys.push(String(uid));
            if (u.referralCode) promoterKeys.push(String(u.referralCode));
            if (u.referCode) promoterKeys.push(String(u.referCode));
        });

        const lvl1Map = new Map();
        const lvl2Map = new Map();
        const lvl3Map = new Map();

        if (promoterKeys.length > 0) {
            // Level 1: referredBy or upline[0]
            const lvl1Agg = await User.aggregate([
                {
                    $match: {
                        $or: [
                            { referredBy: { $in: promoterKeys } },
                            { 'upline.0': { $in: promoterKeys } }
                        ]
                    }
                },
                {
                    $group: {
                        _id: { $ifNull: ['$referredBy', { $arrayElemAt: ['$upline', 0] }] },
                        count: { $sum: 1 },
                        coins: { $sum: { $ifNull: ['$coins', 0] } }
                    }
                }
            ]);
            lvl1Agg.forEach(item => {
                if (item._id) lvl1Map.set(String(item._id), { count: item.count || 0, coins: item.coins || 0 });
            });

            // Level 2 & 3 via upline array
            const uplineAgg = await User.aggregate([
                { $match: { 'upline.1': { $exists: true } } },
                {
                    $facet: {
                        lvl2: [
                            { $match: { 'upline.1': { $in: promoterKeys } } },
                            { $group: { _id: '$upline.1', count: { $sum: 1 }, coins: { $sum: { $ifNull: ['$coins', 0] } } } }
                        ],
                        lvl3: [
                            { $match: { 'upline.2': { $in: promoterKeys } } },
                            { $group: { _id: '$upline.2', count: { $sum: 1 }, coins: { $sum: { $ifNull: ['$coins', 0] } } } }
                        ]
                    }
                }
            ]);

            (uplineAgg[0]?.lvl2 || []).forEach(item => {
                if (item._id) lvl2Map.set(String(item._id), { count: item.count || 0, coins: item.coins || 0 });
            });
            (uplineAgg[0]?.lvl3 || []).forEach(item => {
                if (item._id) lvl3Map.set(String(item._id), { count: item.count || 0, coins: item.coins || 0 });
            });
        }

        // For each MongoDB promotion, map user stats
        const results = mongoPromoters.map((p) => {
            const userData = usersMap.get(p.userId) || {};
            const keys = [p.userId, userData.referralCode, userData.referCode].filter(Boolean).map(String);

            let directCount = 0;
            let directCoins = 0;
            let lvl2Count = 0;
            let lvl2Coins = 0;
            let lvl3Count = 0;
            let lvl3Coins = 0;

            keys.forEach(k => {
                if (lvl1Map.has(k)) {
                    directCount += lvl1Map.get(k).count;
                    directCoins += lvl1Map.get(k).coins;
                }
                if (lvl2Map.has(k)) {
                    lvl2Count += lvl2Map.get(k).count;
                    lvl2Coins += lvl2Map.get(k).coins;
                }
                if (lvl3Map.has(k)) {
                    lvl3Count += lvl3Map.get(k).count;
                    lvl3Coins += lvl3Map.get(k).coins;
                }
            });

            const totalCount = directCount + lvl2Count + lvl3Count;
            const totalCoins = directCoins + lvl2Coins + lvl3Coins;

            return {
                id: p._id,
                userId: p.userId,
                name: userData.displayName || userData.name || 'User',
                email: userData.email || '',
                referralCode: userData.referralCode || userData.referCode || '',
                directRefers: directCount,
                totalRefers: totalCount,
                directReferralCount: directCount,
                totalReferralCount: totalCount,
                totalEarnings: totalCoins,
                coins: totalCoins,
                payoutBlocked: !!userData.payoutBlocked,
                channelName: p.channelName || '',
                priceInInr: Number(p.priceInInr) || 0,
                videoLink: p.videoLink || '',
                promoDate: p.promoDate ? (p.promoDate instanceof Date ? p.promoDate.toISOString().split('T')[0] : String(p.promoDate).split('T')[0]) : ''
            };
        });

        return res.json({
            success: true,
            promoters: results,
        });
    } catch (err) {
        console.error('🔥 Error listing promoters:', err);
        return res.status(500).json({ success: false, message: 'Internal Server Error' });
    }
});

// API: SEARCH USERS TO ADD AS PROMOTER
router.get('/api/promoters/search-users', adminAuth, checkPermission('promoters', 'users'), async (req, res) => {
    try {
        const { app, query } = req.query;
        if (!app || !query) {
            return res.status(400).json({ success: false, message: 'App and query are required' });
        }

        await connectMongo();
        const trimmedQuery = String(query).trim();

        const user = await User.findOne({
            $or: [
                { userId: trimmedQuery },
                { email: trimmedQuery.toLowerCase() },
                { referralCode: trimmedQuery },
                { referCode: trimmedQuery }
            ]
        }).lean();

        if (!user) {
            return res.json({ success: true, users: [] });
        }

        return res.json({
            success: true,
            users: [{
                userId: user.userId,
                name: user.displayName || user.name || 'Unknown',
                email: user.email || '',
                referralCode: user.referralCode || user.referCode || '',
                isPromoter: !!user.isPromoter,
                payoutBlocked: !!user.payoutBlocked,
            }],
        });
    } catch (err) {
        console.error('🔥 Error searching users for promoter:', err);
        return res.status(500).json({ success: false, message: 'Internal Server Error' });
    }
});

// API: ADD PROMOTER FLAG (and create multi-promotion entry)
router.post('/api/promoters/add', adminAuth, checkPermission('promoters', 'users'), async (req, res) => {
    try {
        const { app, userId, channelName, priceInInr, videoLink, promoDate } = req.body;
        if (!app || !userId) {
            return res.status(400).json({ success: false, message: 'App and userId are required' });
        }

        await connectMongo();
        const userDoc = await User.findOne({ userId: String(userId) });
        if (!userDoc) {
            return res.status(404).json({ success: false, message: 'User not found' });
        }

        await User.updateOne({ userId: String(userId) }, { $set: { isPromoter: true } });

        // Save to MongoDB (allows multiple promotions per user)
        const promoDateObj = promoDate ? new Date(promoDate) : new Date();
        await Promoter.create({
            userId: String(userId),
            app,
            channelName: channelName || '',
            priceInInr: Number(priceInInr) || 0,
            videoLink: videoLink || '',
            promoDate: promoDateObj
        });

        return res.json({
            success: true,
            message: 'Promotion added successfully',
        });
    } catch (err) {
        console.error('🔥 Error adding promoter:', err);
        return res.status(500).json({ success: false, message: 'Internal Server Error' });
    }
});

// API: REMOVE PROMOTER FLAG (remove specific promotion by ID)
router.post('/api/promoters/remove', adminAuth, checkPermission('promoters', 'users'), async (req, res) => {
    try {
        const { app, userId, promoId } = req.body;
        if (!app || !userId) {
            return res.status(400).json({ success: false, message: 'App and userId are required' });
        }

        // Remove from MongoDB
        await connectMongo();
        if (promoId) {
            await Promoter.deleteOne({ _id: promoId });
        } else {
            await Promoter.deleteOne({ userId: String(userId), app });
        }

        // Check if any other promotions remain for this user + app
        const remaining = await Promoter.countDocuments({ userId: String(userId), app });
        if (remaining === 0) {
            await User.updateOne({ userId: String(userId) }, { $set: { isPromoter: false } });
        }

        return res.json({
            success: true,
            message: 'Promotion entry removed successfully',
        });
    } catch (err) {
        console.error('🔥 Error removing promoter:', err);
        return res.status(500).json({ success: false, message: 'Internal Server Error' });
    }
});

// API: GET DETAIL STATS FOR PROMOTER (optionally by promoId)
router.get('/api/promoters/detail', adminAuth, checkPermission('promoters', 'users'), async (req, res) => {
    try {
        const { app, userId, promoId, startDate, endDate, start, end } = req.query;
        if (!app || !userId) {
            return res.status(400).json({ success: false, message: 'App and userId are required' });
        }

        await connectMongo();
        const userDoc = await User.findOne({
            $or: [{ userId: String(userId) }, { uid: String(userId) }]
        }).lean();
        if (!userDoc) {
            return res.status(404).json({ success: false, message: 'User not found' });
        }

        const userData = userDoc;

        // Date bounds parsing
        const effectiveStart = startDate || start;
        const effectiveEnd = endDate || end;
        let startBound = null;
        let endBound = null;
        if (effectiveStart) {
            startBound = new Date(effectiveStart);
        }
        if (effectiveEnd) {
            endBound = new Date(effectiveEnd + (effectiveEnd.includes('T') ? '' : 'T23:59:59.999Z'));
        }

        const keys = [
            String(userData.userId || ''),
            String(userData.uid || ''),
            String(userData.referralCode || ''),
            String(userData.referCode || '')
        ].filter(Boolean);

        const allKeys = Array.from(new Set([
            ...keys,
            ...keys.map(k => k.toLowerCase()),
            ...keys.map(k => k.toUpperCase())
        ]));

        // 1. Level 1 Referred Users
        const lvl1Query = {
            $or: [
                { referredBy: { $in: allKeys } },
                { 'upline.0': { $in: allKeys } }
            ]
        };
        if (startBound || endBound) {
            lvl1Query.createdAt = {};
            if (startBound) lvl1Query.createdAt.$gte = startBound;
            if (endBound) lvl1Query.createdAt.$lte = endBound;
        }
        const lvl1Users = await User.find(lvl1Query).select('userId uid displayName name email coins createdAt').lean();

        // 2. Level 2 Referred Users
        const lvl2Query = {
            'upline.1': { $in: allKeys }
        };
        if (startBound || endBound) {
            lvl2Query.createdAt = {};
            if (startBound) lvl2Query.createdAt.$gte = startBound;
            if (endBound) lvl2Query.createdAt.$lte = endBound;
        }
        const lvl2Users = await User.find(lvl2Query).select('userId uid displayName name email coins createdAt').lean();

        // 3. Level 3 Referred Users
        const lvl3Query = {
            'upline.2': { $in: allKeys }
        };
        if (startBound || endBound) {
            lvl3Query.createdAt = {};
            if (startBound) lvl3Query.createdAt.$gte = startBound;
            if (endBound) lvl3Query.createdAt.$lte = endBound;
        }
        const lvl3Users = await User.find(lvl3Query).select('userId uid displayName name email coins createdAt').lean();

        const mapUser = (u, lvl) => ({
            userId: u.userId,
            name: u.displayName || u.name || 'User',
            email: u.email || '',
            level: lvl,
            coinsEarned: Number(u.coins) || 0,
            coins: Number(u.coins) || 0,
            createdAt: u.createdAt ? (u.createdAt instanceof Date ? u.createdAt.toISOString() : String(u.createdAt)) : ''
        });

        const lvl1List = lvl1Users.map(u => mapUser(u, 1)).sort((a, b) => new Date(b.createdAt) - new Date(a.createdAt));
        const lvl2List = lvl2Users.map(u => mapUser(u, 2)).sort((a, b) => new Date(b.createdAt) - new Date(a.createdAt));
        const lvl3List = lvl3Users.map(u => mapUser(u, 3)).sort((a, b) => new Date(b.createdAt) - new Date(a.createdAt));

        const lvl1Coins = lvl1List.reduce((sum, u) => sum + u.coinsEarned, 0);
        const lvl2Coins = lvl2List.reduce((sum, u) => sum + u.coinsEarned, 0);
        const lvl3Coins = lvl3List.reduce((sum, u) => sum + u.coinsEarned, 0);

        const totalReferrals = lvl1List.length + lvl2List.length + lvl3List.length;
        const totalEarnings = lvl1Coins + lvl2Coins + lvl3Coins;

        // Fetch MongoDB details (optionally by promoId)
        let dbProm = null;
        const appRegex = new RegExp(`^${String(app).replace(/[.*+?^${}()|[\\]\\\\]/g, '\\\\$&')}$`, 'i');
        const userOr = [{ userId: String(userId) }, { uid: String(userId) }];
        const appOr = [{ app: appRegex }, { appName: appRegex }];
        if (promoId) {
            dbProm = await Promoter.findById(promoId);
        } else {
            dbProm = await Promoter.findOne({
                $and: [{ $or: userOr }, { $or: appOr }]
            }).sort({ promoDate: -1 });
            if (!dbProm) {
                dbProm = await Promoter.findOne({ $or: userOr }).sort({ promoDate: -1 });
            }
        }

        return res.json({
            success: true,
            promoter: {
                userId: userData.userId,
                name: userData.displayName || userData.name || 'User',
                email: userData.email || '',
                referralCode: userData.referralCode || userData.referCode || '',
                payoutBlocked: !!userData.payoutBlocked,
                payoutBlockReason: userData.payoutBlockReason || '',
                channelName: dbProm ? dbProm.channelName : '',
                priceInInr: dbProm ? Number(dbProm.priceInInr) || 0 : 0,
                videoLink: dbProm ? dbProm.videoLink : '',
                promoDate: dbProm && dbProm.promoDate ? (dbProm.promoDate instanceof Date ? dbProm.promoDate.toISOString().split('T')[0] : String(dbProm.promoDate).split('T')[0]) : '',
            },
            isBlocked: !!userData.payoutBlocked,
            blockReason: userData.payoutBlockReason || '',
            totals: {
                refers: totalReferrals,
                coins: totalEarnings,
            },
            levels: {
                lvl1: { count: lvl1List.length, coins: lvl1Coins },
                lvl2: { count: lvl2List.length, coins: lvl2Coins },
                lvl3: { count: lvl3List.length, coins: lvl3Coins },
            },
            usersByLevel: {
                lvl1: lvl1List,
                lvl2: lvl2List,
                lvl3: lvl3List,
            },
            stats: {
                totalReferrals,
                totalEarnings,
                level1Count: lvl1List.length,
                level1Earnings: lvl1Coins,
                level2Count: lvl2List.length,
                level2Earnings: lvl2Coins,
                level3Count: lvl3List.length,
                level3Earnings: lvl3Coins,
            },
            referredUsers: lvl1List,
        });
    } catch (err) {
        console.error('🔥 Error fetching promoter detail:', err);
        return res.status(500).json({ success: false, message: 'Internal Server Error' });
    }
});

// API: UPDATE DETAILS OF PROMOTER (MongoDB fields, supporting promoId and payout block)
router.post('/api/promoters/update-details', adminAuth, checkPermission('promoters', 'users'), async (req, res) => {
    try {
        const { app, userId, promoId, channelName, priceInInr, videoLink, promoDate, isBlocked, blockReason } = req.body;
        if (!app || !userId) {
            return res.status(400).json({ success: false, message: 'App and userId are required' });
        }

        await connectMongo();

        // Handle Payout Block toggle if passed
        if (isBlocked !== undefined) {
            await User.updateOne(
                { userId: String(userId) },
                {
                    $set: {
                        payoutBlocked: Boolean(isBlocked),
                        payoutBlockReason: blockReason || '',
                        payoutBlockUpdatedAt: new Date()
                    }
                }
            );
        }

        // Handle Promoter deal details
        if (channelName !== undefined || priceInInr !== undefined || videoLink !== undefined || promoDate !== undefined) {
            const promoDateObj = promoDate ? new Date(promoDate) : new Date();
            const updateData = {
                channelName: channelName || '',
                priceInInr: Number(priceInInr) || 0,
                videoLink: videoLink || '',
                promoDate: promoDateObj
            };

            if (promoId) {
                await Promoter.findByIdAndUpdate(promoId, updateData);
            } else {
                await Promoter.findOneAndUpdate(
                    { userId: String(userId), app },
                    updateData,
                    { upsert: true }
                );
            }
        }

        return res.json({
            success: true,
            message: 'Promoter details updated successfully',
        });
    } catch (err) {
        console.error('🔥 Error updating promoter details:', err);
        return res.status(500).json({ success: false, message: 'Internal Server Error' });
    }
});

// API: GET PROMOTERS COST SUMMARY
router.get('/api/promoters/cost-summary', adminAuth, checkPermission('promoters', 'users'), async (req, res) => {
    try {
        const app = String(req.query?.app || '').trim();
        const { startDate, endDate, start: qStart, end: qEnd } = req.query;
        if (!app) {
            return res.status(400).json({ success: false, message: 'App is required' });
        }

        await connectMongo();
        const tz = 'Asia/Kolkata';
        const nowIST = DateTime.now().setZone(tz);

        const todayStart = nowIST.startOf('day').toJSDate();
        const todayEnd = nowIST.endOf('day').toJSDate();

        const yesterdayStart = nowIST.minus({ days: 1 }).startOf('day').toJSDate();
        const yesterdayEnd = nowIST.minus({ days: 1 }).endOf('day').toJSDate();

        const thisMonthStart = nowIST.startOf('month').toJSDate();
        const thisMonthEnd = nowIST.endOf('month').toJSDate();

        const lastMonthStart = nowIST.minus({ months: 1 }).startOf('month').toJSDate();
        const lastMonthEnd = nowIST.minus({ months: 1 }).endOf('month').toJSDate();

        const effectiveStart = startDate || qStart;
        const effectiveEnd = endDate || qEnd;
        let startBound = null, endBound = null;
        if (effectiveStart) {
            startBound = DateTime.fromISO(effectiveStart, { zone: tz }).startOf('day').toJSDate();
        }
        if (effectiveEnd) {
            endBound = DateTime.fromISO(effectiveEnd, { zone: tz }).endOf('day').toJSDate();
        }

        const appRegex = new RegExp(`^${app.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}$`, 'i');
        const allPromotions = await Promoter.find({
            $or: [
                { app },
                { app: appRegex },
                { app: '' },
                { app: null },
                { app: { $exists: false } }
            ]
        }).lean();

        let todayCost = 0, yesterdayCost = 0, thisMonthCost = 0, lastMonthCost = 0, filteredCost = 0;

        allPromotions.forEach(p => {
            const cost = Number(p.priceInInr || p.price || 0);
            if (!cost) return;

            const d = p.promoDate ? new Date(p.promoDate) : (p.createdAt ? new Date(p.createdAt) : null);
            if (!d || isNaN(d.getTime())) return;
            const dTime = d.getTime();

            if (dTime >= todayStart.getTime() && dTime <= todayEnd.getTime()) todayCost += cost;
            if (dTime >= yesterdayStart.getTime() && dTime <= yesterdayEnd.getTime()) yesterdayCost += cost;
            if (dTime >= thisMonthStart.getTime() && dTime <= thisMonthEnd.getTime()) thisMonthCost += cost;
            if (dTime >= lastMonthStart.getTime() && dTime <= lastMonthEnd.getTime()) lastMonthCost += cost;

            if (startBound || endBound) {
                if ((!startBound || dTime >= startBound.getTime()) && (!endBound || dTime <= endBound.getTime())) {
                    filteredCost += cost;
                }
            } else {
                filteredCost += cost;
            }
        });

        return res.json({
            success: true,
            costs: {
                today: todayCost,
                yesterday: yesterdayCost,
                thisMonth: thisMonthCost,
                lastMonth: lastMonthCost,
                filtered: filteredCost
            },
            todayCost,
            yesterdayCost,
            thisMonthCost,
            lastMonthCost,
            filteredCost
        });
    } catch (err) {
        console.error('🔥 Error fetching cost summary:', err);
        return res.status(500).json({ success: false, message: 'Internal Server Error' });
    }
});

// API: CALCULATE PROFIT & LOSS WITH 30% INVALID CUT AND 10% COMMISSION DEDUCTION
router.post('/api/promoters/profit-loss', adminAuth, checkPermission('promoters', 'users'), async (req, res) => {
    try {
        const { app, startDate, endDate, start: bodyStart, end: bodyEnd } = req.body;
        let usdToInrRate = Number(req.body.usdToInrRate || 95);

        if (!app) {
            return res.status(400).json({ success: false, message: 'App parameter required' });
        }

        const tz = 'Asia/Kolkata';
        const nowIST = DateTime.now().setZone(tz);
        const todayStart = nowIST.startOf('day').toJSDate();
        const todayEnd = nowIST.endOf('day').toJSDate();

        const effectiveStart = startDate || bodyStart;
        const effectiveEnd = endDate || bodyEnd;
        let start = null, end = null;
        if (effectiveStart) {
            start = DateTime.fromISO(effectiveStart, { zone: tz }).startOf('day').toJSDate();
        }
        if (effectiveEnd) {
            end = DateTime.fromISO(effectiveEnd, { zone: tz }).endOf('day').toJSDate();
        }

        await connectMongo();

        let earningConfig = { adEcpm: 0.5, offerwallRate: 5100, readEarnRate: 1.00 };
        try {
            const appDataDoc = await AppData.findOne({
                $or: [{ appName: app }, { key: 'appData' }]
            }).lean();
            if (appDataDoc) {
                earningConfig = appDataDoc.earningConfig || appDataDoc.config?.earningConfig || earningConfig;
            }
        } catch (e) { }

        const rewardQuery = {};
        if (start || end) {
            rewardQuery.timestamp = {};
            if (start) rewardQuery.timestamp.$gte = start;
            if (end) rewardQuery.timestamp.$lte = end;
        }

        const allRewards = await RewardHistory.find(rewardQuery).select('coins timestamp provider').lean();

        let adsEarningsUsd = 0;
        let offerwallEarningsUsd = 0;
        let readEarnEarningsUsd = 0;

        allRewards.forEach(rec => {
            const provider = String(rec.provider || '').trim().toLowerCase();
            const coins = Number(rec.coins) || 0;

            if (provider.includes('read & earn') || provider.includes('read')) {
                const metrics = getEarningMetrics(coins, 'read_earn', earningConfig);
                readEarnEarningsUsd += metrics.earnings;
            } else {
                const adsProviders = [
                    'streaks', 'daily check-in', 'check-in', 'super offer', 'game gems', 'app install gems',
                    'battle free join', 'battle arena free join', 'battle arena', 'watch & earn', 'watch video',
                    'daily tasks', 'daily task', 'arrow wave', 'diamond catch'
                ];
                const isAds = adsProviders.some(p => provider.includes(p) || p.includes(provider));
                if (isAds) {
                    const metrics = getEarningMetrics(coins, 'ads', earningConfig);
                    adsEarningsUsd += metrics.earnings;
                } else if (!provider.includes('referral')) {
                    // Offerwall / Survey
                    const metrics = getEarningMetrics(coins, 'offerwall', earningConfig);
                    offerwallEarningsUsd += metrics.earnings;
                }
            }
        });

        const grossEarningsUsd = adsEarningsUsd + offerwallEarningsUsd + readEarnEarningsUsd;
        const grossEarningsInr = grossEarningsUsd * usdToInrRate;

        // Apply Deductions in Sequence:
        // A. 30% Invalid Traffic Cut
        const invalidCutInr = grossEarningsInr * 0.30;
        const postInvalidInr = grossEarningsInr - invalidCutInr;

        // B. 10% Commission on the remaining amount
        const commissionCutInr = postInvalidInr * 0.10;
        const netAppRevenueInr = postInvalidInr - commissionCutInr;

        // 1.5 Fetch Successful Payouts Sent to Users
        const mongoPayoutQuery = {
            status: 'success'
        };
        if (start || end) {
            mongoPayoutQuery.processTimestamp = {};
            if (start) mongoPayoutQuery.processTimestamp.$gte = start;
            if (end) mongoPayoutQuery.processTimestamp.$lte = end;
        }
        const payoutsList = await PayoutRecord.find(mongoPayoutQuery).lean();
        let totalPayoutsInr = 0;
        payoutsList.forEach(d => {
            totalPayoutsInr += Number(d.amount || 0);
        });

        // 2. Fetch Promoter costs from MongoDB
        let promoMatch = {};
        if (app) {
            const appRegex = new RegExp(`^${String(app).replace(/[.*+?^${}()|[\\]\\\\]/g, '\\\\$&')}$`, 'i');
            promoMatch.$or = [{ app: appRegex }, { appName: appRegex }];
        }
        if (start || end) {
            promoMatch.promoDate = {};
            if (start) promoMatch.promoDate.$gte = start;
            if (end) promoMatch.promoDate.$lte = end;
        }

        let promotions = await Promoter.find(promoMatch).lean();
        if (promotions.length === 0 && app) {
            const fallbackMatch = {};
            if (start || end) {
                fallbackMatch.promoDate = {};
                if (start) fallbackMatch.promoDate.$gte = start;
                if (end) fallbackMatch.promoDate.$lte = end;
            }
            promotions = await Promoter.find(fallbackMatch).lean();
        }
        let promoterCostInr = 0;
        promotions.forEach(p => {
            promoterCostInr += Number(p.priceInInr || p.price || 0);
        });

        // 3. Net Profit / Loss
        const netProfitLossInr = netAppRevenueInr - promoterCostInr - totalPayoutsInr;

        return res.json({
            success: true,
            appName: app,
            startDate: effectiveStart || 'Lifetime',
            endDate: effectiveEnd || 'Lifetime',
            usdToInrRate,
            netProfit: Number(netProfitLossInr.toFixed(2)),
            totalRevenue: Number(netAppRevenueInr.toFixed(2)),
            totalCost: promoterCostInr,
            earningsUsd: Number(grossEarningsUsd.toFixed(4)),
            grossEarningsInr: Number(grossEarningsInr.toFixed(2)),
            invalidCutInr: Number(invalidCutInr.toFixed(2)),
            commissionCutInr: Number(commissionCutInr.toFixed(2)),
            netAppRevenueInr: Number(netAppRevenueInr.toFixed(2)),
            promoterCostInr,
            netProfitLossInr: Number(netProfitLossInr.toFixed(2)),
            payoutsTotalInr: Number(totalPayoutsInr.toFixed(2)),
            breakdown: {
                adsUsd: Number(adsEarningsUsd.toFixed(4)),
                offerwallUsd: Number(offerwallEarningsUsd.toFixed(4)),
                readEarnUsd: Number(readEarnEarningsUsd.toFixed(4))
            }
        });
    } catch (err) {
        console.error('🔥 Profit/Loss calculation error:', err);
        return res.status(500).json({ success: false, message: 'Internal Server Error' });
    }
});

// UPDATE USER DATA
router.post('/api/update-user-data', adminAuth, checkPermission('users', 'userActivity'), async (req, res) => {
    try {
        console.log("📥 Incoming /api/update-user-data request body:", JSON.stringify(req.body, null, 2));
        const { app, userId, updates } = req.body;

        if (!app || !userId) {
            console.log("❌ Missing app or userId in request body");
            return res.status(400).json({ success: false, message: 'app and userId are required' });
        }

        if (!updates || typeof updates !== 'object') {
            console.log("❌ Missing updates or updates is not an object");
            return res.status(400).json({ success: false, message: 'updates must be an object' });
        }

        await connectMongo();
        const targetUserId = String(userId).trim();
        let userDoc = await User.findOne({
            $or: [
                { userId: targetUserId },
                { email: targetUserId.toLowerCase() },
                { gmail: targetUserId.toLowerCase() },
                { firebaseUid: targetUserId }
            ]
        });
        if (!userDoc) {
            return res.status(404).json({ success: false, message: 'User not found' });
        }

        const updateOps = {};
        const redeemTaskProgressUpdates = (updates.redeemTaskProgress && typeof updates.redeemTaskProgress === 'object' && !Array.isArray(updates.redeemTaskProgress))
            ? updates.redeemTaskProgress
            : null;

        for (const [key, value] of Object.entries(updates)) {
            if (key === 'redeemTaskProgress') continue;
            let parsedValue = value;

            if (value === 'true' || value === true) {
                parsedValue = true;
            } else if (value === 'false' || value === false) {
                parsedValue = false;
            } else if (
                typeof value === 'string' &&
                !isNaN(Number(value)) &&
                value !== '' &&
                !['mobileNo', 'email', 'name', 'displayName', 'userName', 'photoUrl', 'country', 'source', 'referralCode', 'referCode', 'superOfferAssignType'].includes(key)
            ) {
                parsedValue = Number(value);
            }

            if (key === 'blocked' || key === 'isBlocked') {
                updateOps['blocked'] = parsedValue;
                updateOps['isBlocked'] = parsedValue;
            } else if (key === 'todayWithdrawCount' || key === 'dailyWithdrawCount') {
                const { DateTime } = require('luxon');
                updateOps['dailyWithdrawCount'] = Math.max(0, Number(parsedValue) || 0);
                updateOps['dailyWithdrawDateStr'] = DateTime.now().setZone('Asia/Kolkata').toISODate();
            } else if (key === 'name' || key === 'displayName' || key === 'userName') {
                updateOps['name'] = parsedValue;
                updateOps['displayName'] = parsedValue;
                updateOps['userName'] = parsedValue;
            } else if (key === 'referralCode' || key === 'referCode') {
                updateOps['referralCode'] = parsedValue;
                updateOps['referCode'] = parsedValue;
            } else if (key === 'referredBy' || key === 'appliedReferCode') {
                const cleanRef = String(parsedValue || '').trim();
                if (cleanRef && cleanRef !== 'None' && cleanRef !== '-' && cleanRef !== 'none' && cleanRef !== 'null') {
                    const escapedRef = cleanRef.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
                    const refUserDoc = await User.findOne({
                        $or: [
                            { userId: cleanRef },
                            { referralCode: cleanRef },
                            { referralCode: new RegExp('^' + escapedRef + '$', 'i') }
                        ],
                        userId: { $ne: targetUserId }
                    }).lean();

                    if (refUserDoc) {
                        updateOps['referredBy'] = refUserDoc.userId;
                        updateOps['referred'] = true;
                        updateOps['appliedReferCode'] = refUserDoc.referralCode || cleanRef;
                        updateOps['upline'] = [refUserDoc.userId, ...(refUserDoc.upline || [])].slice(0, 3);
                    } else {
                        // Direct / external / promoter referral code
                        updateOps['referredBy'] = cleanRef;
                        updateOps['referred'] = true;
                        updateOps['appliedReferCode'] = cleanRef;
                        updateOps['upline'] = [];
                    }
                } else {
                    updateOps['referredBy'] = '';
                    updateOps['referred'] = false;
                    updateOps['appliedReferCode'] = '';
                    updateOps['upline'] = [];
                }
            } else {
                updateOps[key] = parsedValue;
            }
        }

        const now = new Date();
        const istOffset = 5.5 * 60 * 60 * 1000;
        const istNow = new Date(now.getTime() + istOffset);
        const todayIstDateStr = istNow.toISOString().split('T')[0];

        if (updates.isSuperOfferAssignedToday !== undefined) {
            const isAssigned = (updates.isSuperOfferAssignedToday === 'true' || updates.isSuperOfferAssignedToday === true);
            if (isAssigned) {
                updateOps.superOfferAssignedDateStr = todayIstDateStr;
                if (!userDoc.superOfferAssignedAt) {
                    updateOps.superOfferAssignedAt = new Date();
                }
            } else {
                updateOps.superOfferAssignedDateStr = '';
                updateOps.superOfferAssignedAt = null;
            }
            delete updateOps.isSuperOfferAssignedToday;
        }

        if (updates.isGameAssignedToday !== undefined) {
            const isAssigned = (updates.isGameAssignedToday === 'true' || updates.isGameAssignedToday === true);
            if (isAssigned) {
                updateOps.gameAssignedDateStr = todayIstDateStr;
                if (!userDoc.gameAssignedAt) {
                    updateOps.gameAssignedAt = new Date();
                }
            } else {
                updateOps.gameAssignedDateStr = '';
                updateOps.gameAssignedAt = null;
            }
            delete updateOps.isGameAssignedToday;
        }

        if (updateOps.superOfferAssignedAt) {
            const dateObj = new Date(updateOps.superOfferAssignedAt);
            if (!isNaN(dateObj.getTime())) {
                const istDate = new Date(dateObj.getTime() + istOffset);
                updateOps.superOfferAssignedDateStr = istDate.toISOString().split('T')[0];
            }
        }

        if (updateOps.gameAssignedAt) {
            const dateObj = new Date(updateOps.gameAssignedAt);
            if (!isNaN(dateObj.getTime())) {
                const istDate = new Date(dateObj.getTime() + istOffset);
                updateOps.gameAssignedDateStr = istDate.toISOString().split('T')[0];
            }
        }

        if (updateOps.battleInstallTaskAssignedDate) {
            const dateObj = new Date(updateOps.battleInstallTaskAssignedDate);
            if (!isNaN(dateObj.getTime())) {
                const istDate = new Date(dateObj.getTime() + istOffset);
                updateOps.battleInstallTaskAssignedDateStr = istDate.toISOString().split('T')[0];
            }
        }

        if (updates.superOfferClaimsToday !== undefined) {
            updateOps.superOfferClaimsToday = Number(updates.superOfferClaimsToday) || 0;
            updateOps.superOfferClaimsDateStr = todayIstDateStr;
            if (updateOps.superOfferClaimsToday === 0 && updates.isSuperOfferUnlocked === undefined) {
                updateOps.lastSuperOfferClaim = null;
                updateOps.isSuperOfferUnlocked = false;
                updateOps.superOfferUnlockedAt = null;
            }
        }

        if (updates.isSuperOfferUnlocked !== undefined) {
            const isUnlockedBool = updates.isSuperOfferUnlocked === true || updates.isSuperOfferUnlocked === 'true';
            updateOps.isSuperOfferUnlocked = isUnlockedBool;
            if (isUnlockedBool) {
                updateOps.superOfferUnlockedAt = new Date();
                const appDataDoc = await AppData.findOne({ key: 'appData' }).lean() || await AppData.findOne().lean();
                const superOfferConfig = appDataDoc?.config?.superOfferConfig || appDataDoc?.superOfferConfig || {};
                updateOps.superOfferUnlockedMethod = Number(superOfferConfig?.activeMethod || 4);
            } else {
                updateOps.superOfferUnlockedAt = null;
                updateOps.superOfferUnlockedMethod = null;
                await snapshotService.closeActiveForUsers([userDoc?.userId, userDoc?.email, userDoc?.gmail], 'expired').catch(() => { });
            }
        }

        // If admin updated task settings, set today assigned date so verify handler respects admin values
        if (
            updateOps.gameDailyLimit !== undefined ||
            updateOps.gameClaimsToday !== undefined ||
            updateOps.superOfferLimit !== undefined ||
            updateOps.superOfferGapMinutes !== undefined ||
            updateOps.superOfferGameInstallTriggerAt !== undefined ||
            updateOps.superOfferAssignType !== undefined ||
            updateOps.superOfferGemsRequired !== undefined ||
            updateOps.superOfferClaimsToday !== undefined
        ) {
            if (updates.superOfferAssignedAt === undefined && updateOps.superOfferAssignedAt === undefined) {
                updateOps.superOfferAssignedDateStr = todayIstDateStr;
                updateOps.superOfferAssignedAt = new Date();
            }
            if (updates.gameAssignedAt === undefined && updateOps.gameAssignedAt === undefined) {
                updateOps.gameAssignedDateStr = todayIstDateStr;
                updateOps.gameAssignedAt = new Date();
            }
        }

        // Sync Redeem Check / App Task Presets progress into UserDailyChallenge & linked User counters
        const udcProgressSet = {};
        if (redeemTaskProgressUpdates) {
            const aliasMap = {
                daily_challenge: ['daily_challenge', 'daily_task'],
                daily_task: ['daily_task', 'daily_challenge'],
                read_and_earn: ['read_and_earn', 'read_earn'],
                read_earn: ['read_earn', 'read_and_earn'],
                watch_earn: ['watch_earn', 'watch_video'],
                watch_video: ['watch_video', 'watch_earn'],
                arrow_wave: ['arrow_wave', 'diamond_catch'],
                diamond_catch: ['diamond_catch', 'arrow_wave'],
            };
            for (const [rawKey, rawCount] of Object.entries(redeemTaskProgressUpdates)) {
                const cleanKey = String(rawKey || '').trim().toLowerCase().replace(/[^a-z0-9_]/g, '');
                if (!cleanKey) continue;
                const countNum = Math.max(0, Math.trunc(Number(rawCount) || 0));
                const keysToWrite = aliasMap[cleanKey] || [cleanKey];
                for (const targetK of keysToWrite) {
                    udcProgressSet[`taskProgress.${targetK}`] = countNum;
                }

                if ((cleanKey === 'arrow_wave' || cleanKey === 'diamond_catch') && updateOps.gameClaimsToday === undefined) {
                    updateOps.gameClaimsToday = countNum;
                    updateOps.gameAssignedDateStr = todayIstDateStr;
                    if (!updateOps.gameAssignedAt) updateOps.gameAssignedAt = new Date();
                } else if (cleanKey === 'super_offer' && updateOps.superOfferClaimsToday === undefined) {
                    updateOps.superOfferClaimsToday = countNum;
                    updateOps.superOfferClaimsDateStr = todayIstDateStr;
                } else if (cleanKey === 'battle_arena' && updateOps.freeBattlesJoinedToday === undefined) {
                    updateOps.freeBattlesJoinedToday = countNum;
                    updateOps.battleInstallTaskAssignedDateStr = todayIstDateStr;
                    if (!updateOps.battleInstallTaskAssignedDate) updateOps.battleInstallTaskAssignedDate = new Date();
                } else if (cleanKey === 'daily_checkin' && countNum >= 1 && updateOps.streakClaimed === undefined) {
                    updateOps.streakClaimed = true;
                    updateOps.lastStreakDateStr = todayIstDateStr;
                }
            }
        }
        if (updateOps.gameClaimsToday !== undefined) {
            const gc = Math.max(0, Number(updateOps.gameClaimsToday) || 0);
            if (udcProgressSet['taskProgress.arrow_wave'] === undefined) {
                udcProgressSet['taskProgress.arrow_wave'] = gc;
            }
            if (udcProgressSet['taskProgress.diamond_catch'] === undefined) {
                udcProgressSet['taskProgress.diamond_catch'] = gc;
            }
        }
        if (updateOps.superOfferClaimsToday !== undefined && udcProgressSet['taskProgress.super_offer'] === undefined) {
            udcProgressSet['taskProgress.super_offer'] = Math.max(0, Number(updateOps.superOfferClaimsToday) || 0);
        }
        if (updateOps.freeBattlesJoinedToday !== undefined && udcProgressSet['taskProgress.battle_arena'] === undefined) {
            udcProgressSet['taskProgress.battle_arena'] = Math.max(0, Number(updateOps.freeBattlesJoinedToday) || 0);
        }
        if (Object.keys(udcProgressSet).length > 0) {
            const UserDailyChallenge = require('../admin/models/userDailyChallenge');
            await UserDailyChallenge.findOneAndUpdate(
                { userId: userDoc.userId, dateStr: todayIstDateStr },
                { $set: udcProgressSet },
                { upsert: true, setDefaultsOnInsert: true }
            );
        }

        if (
            updateOps.battleInstallTaskNumber !== undefined ||
            updateOps.battleInstallTaskCompletedToday !== undefined ||
            updateOps.battleDailyLimit !== undefined ||
            updateOps.freeBattlesJoinedToday !== undefined
        ) {
            if (updates.battleInstallTaskAssignedDate === undefined && updateOps.battleInstallTaskAssignedDate === undefined) {
                updateOps.battleInstallTaskAssignedDateStr = todayIstDateStr;
                updateOps.battleInstallTaskAssignedDate = new Date();
            }
        }

        // Check if coins were updated by admin
        if (updateOps.coins !== undefined) {
            const oldCoins = Number(userDoc.coins) || 0;
            const newCoins = Number(updateOps.coins) || 0;
            const diff = newCoins - oldCoins;

            if (diff !== 0) {
                const isAdd = diff > 0;
                const providerLabel = isAdd ? 'Added By Admin' : 'Deducted By Admin';
                const orderId = `${isAdd ? 'BONUS' : 'DEDUCT'}_${Date.now()}_${Math.floor(1000 + Math.random() * 9000)}`;

                await RewardHistory.create({
                    appName: userDoc.appName || app || '',
                    orderId: orderId,
                    userId: userDoc.userId,
                    userName: userDoc.displayName || userDoc.name || 'User',
                    email: userDoc.email || '',
                    coins: diff,
                    provider: providerLabel,
                    offerName: isAdd ? 'Admin Coins Addition' : 'Admin Coins Deduction',
                    timestamp: new Date(),
                }).catch(err => console.error('⚠️ RewardHistory create warning:', err));

                // Send OneSignal push notification
                try {
                    const sendNotificationViaApi = require('../admin/middlewares/send-notification-api');
                    await sendNotificationViaApi({
                        userId: userDoc.userId,
                        title: isAdd ? '💰 Balance Added!' : '📉 Balance Deducted',
                        body: isAdd
                            ? `🎉 Added +${diff} coins to your account.`
                            : `⚠️ Deducted ${Math.abs(diff)} coins from your account.`,
                    });
                } catch (pushErr) {
                    console.error('⚠️ OneSignal push error:', pushErr?.message || pushErr);
                }
            }
        }

        await User.updateOne({ _id: userDoc._id }, { $set: updateOps });

        // Invalidate Redis user cache
        try {
            if (cacheService && cacheService.del) {
                await cacheService.del('so_user_' + userDoc.userId);
                await cacheService.del('user_data_' + userDoc.userId);
            }
        } catch (_) { }

        return res.json({ success: true, message: 'User data updated successfully' });
    } catch (err) {
        console.error('🔥 Error updating user data:', err);
        return res.status(500).json({ success: false, message: 'Internal Server Error' });
    }
});

async function getReferralStats(userId) {
    if (!userId) {
        return {
            totalCount: 0,
            totalCoins: 0,
            level1Count: 0,
            level2Count: 0,
            level3Count: 0,
            level1Coins: 0,
            level2Coins: 0,
            level3Coins: 0,
            inviteHistory: [],
        };
    }

    try {
        await connectMongo();
        const userDoc = await User.findOne({ userId: String(userId) }).lean();
        const refCode = userDoc?.referralCode || userDoc?.referCode || userId;

        const refUsers = await User.find({
            $or: [{ referredBy: refCode }, { referredBy: String(userId) }]
        }).sort({ createdAt: -1 }).lean();

        const inviteHistory = refUsers.map(u => ({
            email: u.email || '',
            referredEmail: u.email || '',
            userId: u.userId,
            level: 1,
            coins: u.coins || 0,
            firstLogin: toIsoDate(u.createdAt),
            timestamp: toIsoDate(u.createdAt),
        }));

        const totalCoins = refUsers.reduce((sum, u) => sum + (Number(u.coins) || 0), 0);

        return {
            totalCount: refUsers.length,
            totalCoins,
            level1Count: refUsers.length,
            level2Count: 0,
            level3Count: 0,
            level1Coins: totalCoins,
            level2Coins: 0,
            level3Coins: 0,
            inviteHistory,
        };
    } catch (err) {
        console.error('🔥 Error getting referral stats from Mongo:', err);
        return {
            totalCount: 0,
            totalCoins: 0,
            level1Count: 0,
            level2Count: 0,
            level3Count: 0,
            level1Coins: 0,
            level2Coins: 0,
            level3Coins: 0,
            inviteHistory: [],
        };
    }
}

function rangeToDates(range, startDateStr, endDateStr) {
    let start = null, end = null;
    const zone = 'Asia/Kolkata';
    const now = DateTime.now().setZone(zone);

    if (range === 'today') {
        start = now.startOf('day').toJSDate();
        end = now.endOf('day').toJSDate();
    } else if (range === 'yesterday') {
        start = now.minus({ days: 1 }).startOf('day').toJSDate();
        end = now.minus({ days: 1 }).endOf('day').toJSDate();
    } else if (range === 'last7') {
        start = now.minus({ days: 6 }).startOf('day').toJSDate();
        end = now.endOf('day').toJSDate();
    } else if (range === 'this_month') {
        start = now.startOf('month').toJSDate();
        end = now.endOf('month').toJSDate();
    } else if (range === 'last_month') {
        start = now.minus({ months: 1 }).startOf('month').toJSDate();
        end = now.minus({ months: 1 }).endOf('month').toJSDate();
    } else if (range === 'custom') {
        if (startDateStr) {
            const parsed = DateTime.fromISO(startDateStr, { zone });
            if (parsed.isValid) start = parsed.startOf('day').toJSDate();
        }
        if (endDateStr) {
            const parsed = DateTime.fromISO(endDateStr, { zone });
            if (parsed.isValid) end = parsed.endOf('day').toJSDate();
        }
    }
    return { start, end };
}

// DASHBOARD HOME STATS
router.post('/dashboard-home-stats', adminAuth, async (req, res) => {
    try {
        const app = String(req.body?.app || '').trim();
        const range = String(req.body?.range || 'today').trim();
        const startDate = String(req.body?.startDate || '').trim();
        const endDate = String(req.body?.endDate || '').trim();

        if (!app) {
            return res.status(400).json({
                success: false,
                message: 'app param required',
            });
        }

        const cacheKey = JSON.stringify({ app, range, startDate, endDate });
        const cached = getDashboardCache(cacheKey);
        if (cached) return res.json({ success: true, data: cached });

        await connectMongo();

        const { start, end } = rangeToDates(range, startDate, endDate);
        if (!start || !end) {
            return res.status(400).json({
                success: false,
                message: 'Invalid range filters',
            });
        }

        const buckets = buildDailyBuckets(start, end, 31);
        if (!buckets.length) {
            return res.status(400).json({
                success: false,
                message: 'Range too large. Max 31 days allowed.',
            });
        }

        const conversionRate = await getAppConversionRate();

        const [
            totalUsersCount,
            activeUsersCount,
            blockedUsersCount,
            registeredInPeriodCount,
            totalCoinsAgg,
            payoutsList
        ] = await Promise.all([
            User.countDocuments({}),
            User.countDocuments({ lastActiveAt: { $gte: start, $lte: end } }),
            User.countDocuments({ isBlocked: true }),
            User.countDocuments({ createdAt: { $gte: start, $lte: end } }),
            User.aggregate([{ $group: { _id: null, total: { $sum: '$coins' } } }]),
            PayoutRecord.find({
                status: 'success',
                $or: [
                    { processTimestamp: { $gte: start, $lte: end } },
                    { timestamp: { $gte: start, $lte: end } },
                    { updatedAt: { $gte: start, $lte: end } },
                    { createdAt: { $gte: start, $lte: end } }
                ]
            }).lean()
        ]);

        const totalCoinsUsers = totalCoinsAgg[0]?.total || 0;

        const todayPayout = payoutsList.reduce((sum, d) => {
            const byAmount = Number(d.amount);
            if (Number.isFinite(byAmount) && byAmount > 0) {
                return sum + byAmount;
            }
            return sum;
        }, 0);

        const graph = await Promise.all(buckets.map(async (bucket) => {
            const [regCount, activeCount] = await Promise.all([
                User.countDocuments({ createdAt: { $gte: bucket.start, $lte: bucket.end } }),
                User.countDocuments({ lastActiveAt: { $gte: bucket.start, $lte: bucket.end } })
            ]);

            return {
                label: bucket.label,
                registrations: regCount,
                active: activeCount,
            };
        }));

        const payload = {
            range,
            rangeStart: start.toISOString(),
            rangeEnd: end.toISOString(),
            conversionRate,
            totalUsers: totalUsersCount,
            activeUsers: activeUsersCount,
            todayRegisteredUsers: registeredInPeriodCount,
            blockedUsers: blockedUsersCount,
            todayPayout: Number(todayPayout.toFixed(2)),
            totalCoinsUsers: Math.max(0, Math.round(totalCoinsUsers)),
            coinsEstimated: false,
            graph,
            lastUpdatedAt: new Date().toISOString(),
        };

        setDashboardCache(cacheKey, payload);
        return res.json({ success: true, data: payload });
    } catch (err) {
        console.error('🔥 Dashboard stats error:', err);
        return res.status(500).json({
            success: false,
            message: 'Internal server error',
        });
    }
});

router.get('/dashboard-user-directory', adminAuth, checkPermission('users', 'userActivity', 'dashboard', 'unusualActivity', 'support', 'payouts', 'wallet'), async (req, res) => {
    try {
        await connectMongo();
        const User = require('../admin/models/user');
        const search = String(req.query?.search || '').trim();
        const limitRaw = Number(req.query?.limit || 10);
        const limit = Math.min(100, Math.max(5, Number.isFinite(limitRaw) ? Math.trunc(limitRaw) : 10));

        let query = {};
        if (search) {
            const escapedSearch = search.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
            const searchRegex = new RegExp(escapedSearch, 'i');
            query = {
                $or: [
                    { email: searchRegex },
                    { displayName: searchRegex },
                    { userId: searchRegex },
                    { firebaseUid: searchRegex },
                    { gaid: searchRegex },
                    { deviceId: searchRegex },
                    { physicalDeviceId: searchRegex },
                    { referralCode: searchRegex }
                ]
            };
        }

        const cursorRaw = req.query?.cursor;
        let offset = 0;
        if (cursorRaw !== undefined && cursorRaw !== null && cursorRaw !== '') {
            const parsed = parseInt(cursorRaw, 10);
            if (!isNaN(parsed) && parsed >= 0) {
                offset = parsed;
            }
        }

        const sortBy = String(req.query?.sortBy || 'firstLogin').trim();
        const sortOrder = String(req.query?.sortOrder || 'desc').toLowerCase() === 'asc' ? 1 : -1;

        const sortFieldMap = {
            name: 'displayName',
            email: 'email',
            coins: 'coins',
            firstLogin: 'createdAt',
            createdAt: 'createdAt',
            blocked: 'isBlocked'
        };

        const sortField = sortFieldMap[sortBy] || 'createdAt';
        const sortObj = {};
        sortObj[sortField] = sortOrder;
        if (sortField !== '_id') {
            sortObj._id = sortOrder;
        }

        const [totalCount, users, conversionRate] = await Promise.all([
            User.countDocuments(query),
            User.find(query)
                .sort(sortObj)
                .skip(offset)
                .limit(limit)
                .lean(),
            getAppConversionRate()
        ]);

        const formattedUsers = users.map(u => ({
            id: u.userId,
            userId: u.userId,
            email: u.email || '',
            name: u.displayName || (u.isGuest ? 'Guest User' : (u.email || 'User')),
            displayName: u.displayName || (u.isGuest ? 'Guest User' : (u.email || 'User')),
            coins: u.coins || 0,
            totalCoins: u.totalCoins || 0,
            referralCode: u.referralCode || 'N/A',
            isGuest: !!u.isGuest,
            blocked: u.isBlocked || false,
            isGoogleAds: !!u.isGoogleAds,
            source: u.source || '',
            ipAddress: u.ipAddress || '',
            joinedAt: u.createdAt ? new Date(u.createdAt).toISOString() : (u.firstLogin ? new Date(u.firstLogin).toISOString() : new Date().toISOString())
        }));

        const hasMore = (offset + users.length) < totalCount;
        const nextCursor = hasMore ? String(offset + limit) : '';

        return res.json({
            success: true,
            rows: formattedUsers,
            users: formattedUsers,
            totalCount,
            hasMore,
            nextCursor,
            conversionRate
        });
    } catch (err) {
        console.error('Error fetching dashboard user directory from MongoDB:', err);
        return res.status(500).json({ success: false, message: 'Server error loading users' });
    }
});

//! ---------------------- CHECK APP STATS ---------------------
router.post('/check-app-stats', adminAuth, async (req, res) => {
    try {
        const {
            app,
            range = 'today',
            startDate,
            endDate
        } = req.body;

        await connectMongo();
        const conversionRate = await getAppConversionRate();
        const { start, end } = rangeToDates(range, startDate, endDate);

        // ===== USERS =====
        let userQuery = {};
        if (start || end) {
            userQuery.createdAt = {};
            if (start) userQuery.createdAt.$gte = start;
            if (end) userQuery.createdAt.$lte = end;
        }

        const usersTotal = await User.countDocuments(userQuery);
        const activeUsers = await User.countDocuments(userQuery);
        const usersResult = [
            { countryLabel: 'IN', count: usersTotal }
        ];

        // ===== REWARDS =====
        let rewardQuery = {};
        if (start || end) {
            rewardQuery.createdAt = {};
            if (start) rewardQuery.createdAt.$gte = start;
            if (end) rewardQuery.createdAt.$lte = end;
        }

        const rewardsList = await RewardRecord.find(rewardQuery).lean();
        const rewardsMap = {};
        let rewardsTotalCoins = 0;
        let referralTotalCoins = 0;

        rewardsList.forEach(d => {
            const provider = (d.provider || d.type || 'In-App Task').toString();
            const coins = (typeof d.coins === 'number') ? d.coins : 0;
            const referralCoins = (typeof d.referralCoins === 'number') ? d.referralCoins : 0;

            if (!rewardsMap[provider]) {
                rewardsMap[provider] = { coins: 0, referralCoins: 0, records: 0 };
            }

            rewardsMap[provider].coins += coins;
            rewardsMap[provider].referralCoins += referralCoins;
            rewardsMap[provider].records += 1;

            rewardsTotalCoins += coins;
            referralTotalCoins += referralCoins;
        });

        const rewardsResult = Object.entries(rewardsMap).map(([provider, val]) => ({
            provider,
            coins: val.coins || 0,
            referralCoins: val.referralCoins || 0,
            coinsInRs: Number(((val.coins || 0) / conversionRate).toFixed(2)),
            records: val.records || 0,
        })).sort((a, b) => b.coins - a.coins);

        // ===== PAYOUTS =====
        const payoutsMap = {};
        let payoutsTotal = 0;

        let mongoPayoutQuery = {};
        if (start || end) {
            mongoPayoutQuery.createdAt = {};
            if (start) mongoPayoutQuery.createdAt.$gte = start;
            if (end) mongoPayoutQuery.createdAt.$lte = end;
        }

        const payoutsList = await PayoutRecord.find(mongoPayoutQuery).lean();
        payoutsList.forEach(d => {
            const method = (d.methodName || 'UPI').toString();
            const coins = (typeof d.coins === 'number') ? d.coins : 0;
            const amountInRs = Number((coins / conversionRate).toFixed(2));

            if (!payoutsMap[method]) {
                payoutsMap[method] = { amount: 0, count: 0 };
            }

            payoutsMap[method].amount += amountInRs;
            payoutsMap[method].count += 1;
            payoutsTotal += amountInRs;
        });

        const payoutsResult = Object.entries(payoutsMap).map(([method, val]) => ({
            methodName: method,
            amount: Number((val.amount || 0).toFixed(2)),
            count: val.count
        }));

        // ==== RESPONSE ====
        return res.json({
            success: true,
            data: {
                users: usersResult,
                usersTotal,
                activeUsers,
                rewards: rewardsResult,
                referralTotalCoins,
                rewardsTotalCoins,
                rewardsTotalRevenue: Number((rewardsTotalCoins / conversionRate).toFixed(2)),
                rewardsTotalRecords: rewardsList.length,
                payouts: payoutsResult,
                payoutsTotal: Number(payoutsTotal.toFixed(2)),
                conversionRate
            }
        });
    } catch (err) {
        console.error('🔥 Error in stats api:', err);
        return res.status(500).json({
            success: false,
            message: 'Internal server error'
        });
    }
});

router.get('/postback-logs', adminAuth, async (req, res) => {
    try {
        await connectMongo();
        const firebaseServices = req.firebaseServices || [];
        const activeApp = pickFirebaseService(firebaseServices, req.query.appName) || firebaseServices[0] || {};

        const logs = await PostbackLogs.find({ appName: activeApp.appName }).sort({ createdAt: -1 }).limit(300);
        res.render('postback-logs', {
            firebaseServices,
            activeAppName: activeApp.appName || '',
            activePage: 'postback-logs',
            logs,
            photo: req.admin && req.admin.username ? req.admin.username.charAt(0).toUpperCase() : 'A'
        });
    } catch (err) {
        console.error('🔥 Error loading postback logs:', err);
        res.status(500).send('Error loading logs');
    }
});

// ============================================
// PAYMENT HISTORY
// ============================================
router.get('/payment-history', adminAuth, checkPermission('payouts'), async (req, res) => {
    try {
        const { name, email } = req.admin;
        const firebaseServices = req.firebaseServices;

        res.render('payment-history', {
            name,
            email,
            photo: name.split(' ').map(part => part[0]).join('').toUpperCase(),
            firebaseServices,
        });
    } catch (err) {
        console.error('❌ Payment history page error:', err);
        res.status(500).send('Error loading payment history');
    }
});

router.post('/payment-history/stats', adminAuth, checkPermission('payouts'), async (req, res) => {
    try {
        const selectedApp = String(req.body?.selectedApp || '').trim();
        const dbState = await getFirestoreForApp(req, selectedApp);

        if (!dbState.ok) {
            return res.status(dbState.status).json({ success: false, message: dbState.message });
        }

        const db = dbState.db;

        await connectMongo();
        const appRegex = selectedApp ? new RegExp(selectedApp.replace(/[^a-zA-Z0-9]/g, '.*'), 'i') : null;
        const mongoQuery = { status: { $regex: /^success$/i } };
        if (appRegex) {
            mongoQuery.$or = [
                { appName: appRegex },
                { appName: { $exists: false } },
                { appName: null },
                { appName: '' }
            ];
        }

        const records = await PayoutRecord.find(mongoQuery).lean();

        const zone = 'Asia/Kolkata';
        const nowIST = DateTime.now().setZone(zone);

        let todayTotal = 0;
        let yesterdayTotal = 0;
        let monthTotal = 0;

        // Date bounds (IST)
        const todayStartIST = nowIST.startOf('day').toJSDate();
        const monthStartIST = nowIST.startOf('month').toJSDate();

        const yesterdayStartIST = nowIST.minus({ days: 1 }).startOf('day').toJSDate();
        const yesterdayEndIST = nowIST.minus({ days: 1 }).endOf('day').toJSDate();

        for (const data of records) {
            const ts = data.processTimestamp || data.updatedAt || data.timestamp;

            // Convert timestamp to Date
            let payoutDate;
            if (ts instanceof Date) {
                payoutDate = ts;
            } else if (ts) {
                payoutDate = new Date(ts);
            } else {
                continue;
            }

            const amount = Number(data.amount ?? 0) || 0;

            // Check if today (IST)
            if (payoutDate >= todayStartIST) {
                todayTotal += amount;
            }

            // Check if yesterday (IST)
            if (payoutDate >= yesterdayStartIST && payoutDate <= yesterdayEndIST) {
                yesterdayTotal += amount;
            }

            // Check if this month (IST)
            if (payoutDate >= monthStartIST) {
                monthTotal += amount;
            }
        }

        const distinctMethods = await PayoutRecord.distinct('methodName', appRegex ? {
            $or: [
                { appName: appRegex },
                { appName: { $exists: false } },
                { appName: null },
                { appName: '' }
            ]
        } : {});

        const availableMethods = Array.from(new Set(
            (distinctMethods || []).map(m => String(m || '').trim()).filter(Boolean)
        )).sort();

        return res.json({
            success: true,
            stats: {
                today: todayTotal,
                yesterday: yesterdayTotal,
                month: monthTotal,
            },
            methods: availableMethods,
        });
    } catch (err) {
        console.error('❌ Payment history stats error:', err);
        return res.status(500).json({ success: false, message: 'Failed to fetch stats' });
    }
});

router.post('/payment-history/list', adminAuth, checkPermission('payouts'), async (req, res) => {
    try {
        const selectedApp = String(req.body?.selectedApp || '').trim();
        const startDate = req.body?.startDate || '';
        const endDate = req.body?.endDate || '';
        const status = String(req.body?.status || 'all').trim().toLowerCase();
        const method = String(req.body?.method || 'all').trim().toLowerCase();
        const search = String(req.body?.search || '').trim();
        const page = Math.max(1, parseInt(req.body?.page || 1) || 1);
        const limit = Math.min(100, Math.max(10, parseInt(req.body?.limit || 20) || 20));

        const dbState = await getFirestoreForApp(req, selectedApp);
        if (!dbState.ok) {
            return res.status(dbState.status).json({ success: false, message: dbState.message });
        }

        const db = dbState.db;
        const zone = 'Asia/Kolkata';

        const query = {};

        const appRegex = selectedApp ? new RegExp(selectedApp.replace(/[^a-zA-Z0-9]/g, '.*'), 'i') : null;
        if (appRegex) {
            query.$or = [
                { appName: appRegex },
                { appName: { $exists: false } },
                { appName: null },
                { appName: '' }
            ];
        }

        if (status !== 'all') {
            query.status = new RegExp(`^${status.trim()}$`, 'i');
        }

        if (method && method !== 'all') {
            const cleanMethod = method.trim().replace(/[^a-zA-Z0-9]/g, '');
            if (cleanMethod) {
                const flexPattern = cleanMethod.split('').join('.*');
                query.methodName = new RegExp(flexPattern, 'i');
            }
        }

        // Date range - checks against either processTimestamp or timestamp
        if (startDate || endDate) {
            const dateRange = {};
            if (startDate) {
                const parsed = DateTime.fromISO(startDate, { zone });
                if (parsed.isValid) {
                    dateRange.$gte = parsed.startOf('day').toJSDate();
                }
            }
            if (endDate) {
                const parsed = DateTime.fromISO(endDate, { zone });
                if (parsed.isValid) {
                    dateRange.$lte = parsed.endOf('day').toJSDate();
                }
            }
            if (Object.keys(dateRange).length > 0) {
                const dateCondition = [
                    { processTimestamp: dateRange },
                    { timestamp: dateRange }
                ];
                if (query.$or) {
                    query.$and = [{ $or: query.$or }, { $or: dateCondition }];
                    delete query.$or;
                } else if (query.$and) {
                    query.$and.push({ $or: dateCondition });
                } else {
                    query.$or = dateCondition;
                }
            }
        }

        // Search
        if (search) {
            const rx = new RegExp(search, 'i');
            const searchOr = [
                { userId: rx },
                { email: rx },
                { orderId: rx },
                { redeemCode: rx },
                { giftCode: rx },
                { giftPin: rx },
                { refId: rx },
                { referenceId: rx },
                { txnId: rx },
                { utr: rx },
                { 'methodDetails.email': rx },
                { 'methodDetails.upiId': rx },
                { 'methodDetails.phone': rx }
            ];

            if (query.$or) {
                query.$and = [{ $or: query.$or }, { $or: searchOr }];
                delete query.$or;
            } else if (query.$and) {
                query.$and.push({ $or: searchOr });
            } else {
                query.$or = searchOr;
            }
        }

        await connectMongo();
        const allRecords = await PayoutRecord.find(query).lean();

        // Sort records so most recently completed/processed or requested records appear first
        allRecords.sort((a, b) => {
            const dateA = new Date(a.processTimestamp || a.updatedAt || a.timestamp || 0).getTime();
            const dateB = new Date(b.processTimestamp || b.updatedAt || b.timestamp || 0).getTime();
            return dateB - dateA;
        });

        const totalCount = allRecords.length;

        const filteredSuccessRecords = allRecords.filter(item => /^success$/i.test(String(item.status || '')));
        const filteredSuccessCount = filteredSuccessRecords.length;
        const filteredSuccessTotal = filteredSuccessRecords.reduce((sum, item) => sum + (Number(item.amount) || 0), 0);

        const filteredFailedTotal = allRecords
            .filter(item => /^failed$/i.test(String(item.status || '')))
            .reduce((sum, item) => sum + (Number(item.amount) || 0), 0);

        const filteredPendingTotal = allRecords
            .filter(item => /^(pending|inprogress)$/i.test(String(item.status || '')))
            .reduce((sum, item) => sum + (Number(item.amount) || 0), 0);

        // Paginate
        const offset = (page - 1) * limit;
        const records = allRecords.slice(offset, offset + limit).map(data => {
            const targetEmail = String(
                data.email ||
                data.methodDetails?.email ||
                data.methodDetails?.upiId ||
                data.methodDetails?.upi ||
                data.methodDetails?.phone ||
                data.methodDetails?.accountNumber ||
                ''
            ).trim();

            const reqTime = data.timestamp instanceof Date ? data.timestamp.toISOString() : (data.timestamp ? new Date(data.timestamp).toISOString() : '');
            const procTime = data.processTimestamp instanceof Date ? data.processTimestamp.toISOString() : (data.processTimestamp ? new Date(data.processTimestamp).toISOString() : '');

            return {
                id: data.orderId,
                orderId: String(data.orderId || ''),
                userId: String(data.userId || ''),
                email: targetEmail,
                methodName: String(data.methodName || '').trim(),
                amount: Number(data.amount ?? 0) || 0,
                coins: Number(data.coins ?? 0) || 0,
                status: String(data.status || ''),
                timestamp: reqTime,
                processTimestamp: procTime,
                txnId: String(data.txnId || ''),
                utr: String(data.utr || ''),
                redeemCode: String(data.redeemCode || data.giftCode || ''),
                giftPin: String(data.giftPin || data.pin || ''),
                refId: String(data.refId || data.referenceId || data.txnId || ''),
                methodDetails: data.methodDetails || {},
                rejectReason: String(data.rejectReason || data.failureReason || ''),
            };
        });

        return res.json({
            success: true,
            total: totalCount,
            filteredSuccessTotal,
            filteredSuccessCount,
            filteredFailedTotal,
            filteredPendingTotal,
            page,
            limit,
            totalPages: Math.ceil(totalCount / limit),
            records,
        });
    } catch (err) {
        console.error('❌ Payment history list error:', err);
        return res.status(500).json({ success: false, message: 'Failed to fetch records' });
    }
});

// Delete Payment History Record by Order ID
router.post('/payment-history/delete', adminAuth, checkPermission('payouts'), async (req, res) => {
    try {
        const orderId = String(req.body?.orderId || '').trim();
        if (!orderId) {
            return res.status(400).json({ success: false, message: 'Order ID is required' });
        }

        await connectMongo();
        await PayoutRecord.deleteMany({ orderId });
        await PayoutHistory.deleteMany({ orderId }).catch(() => { });

        return res.json({
            success: true,
            message: `Payment record ${orderId} deleted successfully.`
        });
    } catch (err) {
        console.error('❌ Payment history delete error:', err);
        return res.status(500).json({ success: false, message: 'Failed to delete payment record' });
    }
});

// Bulk Delete Payment History Records by Order IDs
router.post('/payment-history/delete-bulk', adminAuth, checkPermission('payouts'), async (req, res) => {
    try {
        const orderIds = Array.isArray(req.body?.orderIds) ? req.body.orderIds.map(id => String(id).trim()).filter(Boolean) : [];
        if (!orderIds.length) {
            return res.status(400).json({ success: false, message: 'No Order IDs provided for deletion' });
        }

        await connectMongo();
        const deleteRes = await PayoutRecord.deleteMany({ orderId: { $in: orderIds } });
        await PayoutHistory.deleteMany({ orderId: { $in: orderIds } }).catch(() => { });

        return res.json({
            success: true,
            message: `Successfully deleted ${deleteRes.deletedCount || orderIds.length} payment records.`,
            deletedCount: deleteRes.deletedCount || orderIds.length,
        });
    } catch (err) {
        console.error('❌ Payment history bulk delete error:', err);
        return res.status(500).json({ success: false, message: 'Failed to delete payment records in bulk' });
    }
});

router.get('/payment-history/export', adminAuth, checkPermission('payouts'), async (req, res) => {
    try {
        const selectedApp = String(req.query?.selectedApp || '').trim();
        const startDate = req.query?.startDate || '';
        const endDate = req.query?.endDate || '';
        const status = String(req.query?.status || 'all').trim().toLowerCase();
        const method = String(req.query?.method || 'all').trim().toLowerCase();
        const search = String(req.query?.search || '').trim();

        const dbState = await getFirestoreForApp(req, selectedApp);
        if (!dbState.ok) {
            return res.status(dbState.status).json({ success: false, message: dbState.message });
        }

        const db = dbState.db;
        const zone = 'Asia/Kolkata';

        const query = {};
        const appRegex = selectedApp ? new RegExp(selectedApp.replace(/[^a-zA-Z0-9]/g, '.*'), 'i') : null;
        if (appRegex) {
            query.$or = [
                { appName: appRegex },
                { appName: { $exists: false } },
                { appName: null },
                { appName: '' }
            ];
        }

        if (status !== 'all') {
            query.status = new RegExp(`^${status.trim()}$`, 'i');
        }

        if (method && method !== 'all') {
            const cleanMethod = method.trim().replace(/[^a-zA-Z0-9]/g, '');
            if (cleanMethod) {
                const flexPattern = cleanMethod.split('').join('.*');
                query.methodName = new RegExp(flexPattern, 'i');
            }
        }

        // Date range
        if (startDate || endDate) {
            const dateRange = {};
            if (startDate) {
                const parsed = DateTime.fromISO(startDate, { zone });
                if (parsed.isValid) {
                    dateRange.$gte = parsed.startOf('day').toJSDate();
                }
            }
            if (endDate) {
                const parsed = DateTime.fromISO(endDate, { zone });
                if (parsed.isValid) {
                    dateRange.$lte = parsed.endOf('day').toJSDate();
                }
            }
            if (Object.keys(dateRange).length > 0) {
                const dateCondition = [
                    { processTimestamp: dateRange },
                    { timestamp: dateRange }
                ];
                if (query.$or) {
                    query.$and = [{ $or: query.$or }, { $or: dateCondition }];
                    delete query.$or;
                } else if (query.$and) {
                    query.$and.push({ $or: dateCondition });
                } else {
                    query.$or = dateCondition;
                }
            }
        }

        // Search
        if (search) {
            const rx = new RegExp(search, 'i');
            const searchOr = [
                { userId: rx },
                { email: rx },
                { orderId: rx },
                { redeemCode: rx },
                { giftCode: rx },
                { giftPin: rx },
                { refId: rx },
                { referenceId: rx },
                { txnId: rx },
                { utr: rx },
                { 'methodDetails.email': rx },
                { 'methodDetails.upiId': rx },
                { 'methodDetails.phone': rx }
            ];

            if (query.$or) {
                query.$and = [{ $or: query.$or }, { $or: searchOr }];
                delete query.$or;
            } else if (query.$and) {
                query.$and.push({ $or: searchOr });
            } else {
                query.$or = searchOr;
            }
        }

        await connectMongo();
        const allRecords = await PayoutRecord.find(query).lean();

        // Sort by most recent completion or request
        allRecords.sort((a, b) => {
            const dateA = new Date(a.processTimestamp || a.updatedAt || a.timestamp || 0).getTime();
            const dateB = new Date(b.processTimestamp || b.updatedAt || b.timestamp || 0).getTime();
            return dateB - dateA;
        });

        // CSV header
        const csvRows = ['Order ID,Processed Date,Requested Date,User ID,Destination/Email,Method,Amount,Coins,Status,Redeem Code,PIN,UTR/Transaction ID'];

        for (const item of allRecords) {
            const procDate = item.processTimestamp ? new Date(item.processTimestamp).toLocaleString('en-IN', {
                timeZone: 'Asia/Kolkata',
                day: '2-digit', month: 'short', year: 'numeric',
                hour: '2-digit', minute: '2-digit'
            }) : 'N/A';
            const reqDate = item.timestamp ? new Date(item.timestamp).toLocaleString('en-IN', {
                timeZone: 'Asia/Kolkata',
                day: '2-digit', month: 'short', year: 'numeric',
                hour: '2-digit', minute: '2-digit'
            }) : 'N/A';
            const emailOrDest = String(
                item.email ||
                item.methodDetails?.email ||
                item.methodDetails?.upiId ||
                item.methodDetails?.upi ||
                item.methodDetails?.phone ||
                item.methodDetails?.accountNumber ||
                ''
            ).replace(/,/g, ';');

            const row = [
                String(item.orderId || '').replace(/,/g, ';'),
                procDate.replace(/,/g, ';'),
                reqDate.replace(/,/g, ';'),
                String(item.userId || '').replace(/,/g, ';'),
                emailOrDest,
                String(item.methodName || '').replace(/,/g, ';'),
                Number(item.amount ?? 0) || 0,
                Number(item.coins ?? 0) || 0,
                String(item.status || '').replace(/,/g, ';'),
                String(item.redeemCode || item.giftCode || '').replace(/,/g, ';'),
                String(item.giftPin || '').replace(/,/g, ';'),
                String(item.utr || item.txnId || item.refId || '').replace(/,/g, ';'),
            ];
            csvRows.push(row.join(','));
        }

        const csv = csvRows.join('\n');
        const filename = `payment-history-${DateTime.now().setZone(zone).toFormat('yyyy-MM-dd')}.csv`;

        res.setHeader('Content-Type', 'text/csv');
        res.setHeader('Content-Disposition', `attachment; filename="${filename}"`);
        return res.send(csv);
    } catch (err) {
        console.error('❌ Payment history export error:', err);
        return res.status(500).json({ success: false, message: 'Failed to export' });
    }
});

// ============================================
// REWARD HISTORY
// ============================================
router.get('/manage-reward-history', adminAuth, checkPermission('rewardHistory', 'userActivity'), async (req, res) => {
    try {
        const { name, email } = req.admin;
        const firebaseServices = req.firebaseServices;

        res.render('reward-history', {
            name,
            email,
            photo: name.split(' ').map(part => part[0]).join('').toUpperCase(),
            firebaseServices,
            activePage: 'reward-history'
        });
    } catch (err) {
        console.error('❌ Reward history page error:', err);
        res.status(500).send('Error loading reward history');
    }
});

router.post('/reward-history/stats', adminAuth, async (req, res) => {
    try {
        const selectedApp = String(req.body?.selectedApp || '').trim();
        await connectMongo();

        const zone = 'Asia/Kolkata';
        const nowIST = DateTime.now().setZone(zone);

        const todayStart = nowIST.startOf('day').toJSDate();
        const monthStart = nowIST.startOf('month').toJSDate();

        // Build base matches
        const todayMatch = {
            $or: [
                { timestamp: { $gte: todayStart } },
                { createdAt: { $gte: todayStart } }
            ]
        };
        const monthMatch = {
            $or: [
                { timestamp: { $gte: monthStart } },
                { createdAt: { $gte: monthStart } }
            ]
        };
        const totalMatch = {};

        const cleanApp = selectedApp.toLowerCase().replace(/[^a-z0-9]/g, '');
        const isGameDost = cleanApp === 'gamedost' || cleanApp === 'earngamer2' || cleanApp === 'countnreward' || !selectedApp;

        if (isGameDost) {
            const orQuery = [
                { appName: { $regex: /^(count\s*n\s*reward|diamond\s*panda|earngamer2|game\s*dost)$/i } },
                { appName: '' },
                { appName: null },
                { appName: { $exists: false } }
            ];
            todayMatch.$and = [{ $or: orQuery }];
            monthMatch.$and = [{ $or: orQuery }];
            totalMatch.$or = orQuery;
        } else {
            const appOr = [
                { appName: selectedApp },
                { appName: new RegExp(`^${selectedApp.replace(/[^a-zA-Z0-9]/g, '.*')}$`, 'i') }
            ];
            todayMatch.$and = [{ $or: appOr }];
            monthMatch.$and = [{ $or: appOr }];
            totalMatch.$or = appOr;
        }

        // 1. Today's coins
        const todayRes = await RewardHistory.aggregate([
            { $match: todayMatch },
            {
                $group: {
                    _id: null,
                    total: { $sum: '$coins' }
                }
            }
        ]);
        const todayCoins = todayRes[0]?.total || 0;

        // 2. This Month's coins
        const monthRes = await RewardHistory.aggregate([
            { $match: monthMatch },
            {
                $group: {
                    _id: null,
                    total: { $sum: '$coins' }
                }
            }
        ]);
        const monthCoins = monthRes[0]?.total || 0;

        // 3. Total coins
        const totalRes = await RewardHistory.aggregate([
            { $match: totalMatch },
            {
                $group: {
                    _id: null,
                    total: { $sum: '$coins' }
                }
            }
        ]);
        const totalCoins = totalRes[0]?.total || 0;
        const conversionRate = await getAppConversionRate();

        return res.json({
            success: true,
            conversionRate,
            stats: {
                today: todayCoins,
                month: monthCoins,
                total: totalCoins
            }
        });
    } catch (err) {
        console.error('❌ Reward history stats error:', err);
        return res.status(500).json({ success: false, message: 'Failed to fetch stats' });
    }
});

router.post('/reward-history/list', adminAuth, async (req, res) => {
    try {
        const selectedApp = String(req.body?.selectedApp || '').trim();
        const startDate = req.body?.startDate || '';
        const endDate = req.body?.endDate || '';
        const search = String(req.body?.search || '').trim();
        const page = Math.max(1, parseInt(req.body?.page || 1) || 1);
        const limit = Math.min(100, Math.max(10, parseInt(req.body?.limit || 20) || 20));

        const zone = 'Asia/Kolkata';
        const conditions = [];

        // App selection filter
        const cleanApp = selectedApp.toLowerCase().replace(/[^a-z0-9]/g, '');
        const isGameDost = cleanApp === 'gamedost' || cleanApp === 'earngamer2' || cleanApp === 'countnreward' || !selectedApp;

        if (isGameDost) {
            conditions.push({
                $or: [
                    { appName: { $regex: /^(count\s*n\s*reward|diamond\s*panda|earngamer2|game\s*dost)$/i } },
                    { appName: '' },
                    { appName: null },
                    { appName: { $exists: false } },
                    { provider: { $regex: /^(Super Offer|PubScale|BitLabs|TimeWall|CPX|Monlix|Wannads|Offerwall)/i } }
                ]
            });
        } else {
            conditions.push({
                $or: [
                    { appName: selectedApp },
                    { appName: new RegExp(`^${selectedApp.replace(/[^a-zA-Z0-9]/g, '.*')}$`, 'i') }
                ]
            });
        }

        // Date range
        const dateCond = {};
        if (startDate) {
            const parsed = DateTime.fromISO(startDate, { zone });
            if (parsed.isValid) {
                dateCond.$gte = parsed.startOf('day').toJSDate();
            }
        }
        if (endDate) {
            const parsed = DateTime.fromISO(endDate, { zone });
            if (parsed.isValid) {
                dateCond.$lte = parsed.endOf('day').toJSDate();
            }
        }
        if (Object.keys(dateCond).length > 0) {
            conditions.push({
                $or: [
                    { timestamp: dateCond },
                    { createdAt: dateCond }
                ]
            });
        }

        // Search by userId or provider or orderId
        if (search) {
            conditions.push({
                $or: [
                    { userId: new RegExp(search.replace(/[^a-zA-Z0-9_@.-]/g, ''), 'i') },
                    { provider: new RegExp(search, 'i') },
                    { orderId: new RegExp(search, 'i') }
                ]
            });
        }

        const query = conditions.length > 1 ? { $and: conditions } : (conditions[0] || {});

        await connectMongo();

        const total = await RewardHistory.countDocuments(query);
        const offset = (page - 1) * limit;
        const records = await RewardHistory.find(query)
            .sort({ timestamp: -1, createdAt: -1, _id: -1 })
            .skip(offset)
            .limit(limit)
            .lean();

        const totalPages = Math.ceil(total / limit) || 1;
        const conversionRate = await getAppConversionRate();

        return res.json({
            success: true,
            conversionRate,
            records,
            total,
            page,
            totalPages
        });
    } catch (err) {
        console.error('❌ Reward history list error:', err);
        return res.status(500).json({ success: false, message: 'Failed to fetch reward list' });
    }
});

router.post('/reward-history/delete', adminAuth, checkPermission('rewardHistory', 'users'), async (req, res) => {
    try {
        const { ids } = req.body || {};
        if (!Array.isArray(ids) || ids.length === 0) {
            return res.status(400).json({ success: false, message: 'IDs array is required' });
        }

        await connectMongo();
        const result = await RewardHistory.deleteMany({ _id: { $in: ids } });

        return res.json({
            success: true,
            message: `Successfully deleted ${result.deletedCount} reward history records`,
        });
    } catch (err) {
        console.error('❌ Reward history delete error:', err);
        return res.status(500).json({ success: false, message: 'Failed to delete records' });
    }
});

// ============================================
// SUPER OFFER HISTORY
// ============================================
router.get('/manage-super-offer-history', adminAuth, checkPermission('superOfferHistory', 'superOffer', 'userActivity'), async (req, res) => {
    try {
        const { name, email } = req.admin;
        const firebaseServices = req.firebaseServices;

        res.render('super-offer-history', {
            name,
            email,
            photo: name.split(' ').map(part => part[0]).join('').toUpperCase(),
            firebaseServices,
            activePage: 'super-offer-history'
        });
    } catch (err) {
        console.error('❌ Super offer history page error:', err);
        res.status(500).send('Error loading super offer history');
    }
});

// ============================================
// SUPER OFFER VERIFICATION
// ============================================
router.get('/manage-super-offer-verification', adminAuth, checkPermission('superOfferHistory', 'superOffer', 'userActivity'), async (req, res) => {
    try {
        await connectMongo();
        const { name, email } = req.admin;
        const firebaseServices = req.firebaseServices;

        const approvedScreenshotsCount = await ScreenshotProof.countDocuments({
            status: 'approved',
            imageUrl: { $exists: true, $ne: '' }
        }).catch(() => 0);

        res.render('super-offer/verification', {
            name,
            email,
            photo: name.split(' ').map(part => part[0]).join('').toUpperCase(),
            firebaseServices,
            activePage: 'super-offer-verification',
            approvedScreenshotsCount: approvedScreenshotsCount || 0
        });
    } catch (err) {
        console.error('❌ Super offer verification page error:', err);
        res.status(500).send('Error loading super offer verification');
    }
});

router.post('/super-offer-history/stats', adminAuth, async (req, res) => {
    try {
        const selectedApp = String(req.body?.selectedApp || '').trim();
        await connectMongo();

        const zone = 'Asia/Kolkata';
        const nowIST = DateTime.now().setZone(zone);

        const todayStart = nowIST.startOf('day').toJSDate();
        const monthStart = nowIST.startOf('month').toJSDate();

        const todayMatch = {
            $or: [
                { completedAt: { $gte: todayStart } },
                { installedAt: { $gte: todayStart } },
                { createdAt: { $gte: todayStart } }
            ],
            status: { $in: ['completed', 'approved'] }
        };

        const monthMatch = {
            $or: [
                { completedAt: { $gte: monthStart } },
                { installedAt: { $gte: monthStart } },
                { createdAt: { $gte: monthStart } }
            ],
            status: { $in: ['completed', 'approved'] }
        };

        const [todayRes, monthRes, inProgressCount, completedCount] = await Promise.all([
            SuperOfferHistory.aggregate([
                { $match: todayMatch },
                { $group: { _id: null, total: { $sum: '$coins' } } }
            ]),
            SuperOfferHistory.aggregate([
                { $match: monthMatch },
                { $group: { _id: null, total: { $sum: '$coins' } } }
            ]),
            SuperOfferHistory.countDocuments({ status: { $in: ['in_progress', 'pending', 'pending_proof', 'pending_upload'] } }),
            SuperOfferHistory.countDocuments({ status: { $in: ['completed', 'approved'] } })
        ]);

        return res.json({
            success: true,
            stats: {
                todayCoins: todayRes[0]?.total || 0,
                monthCoins: monthRes[0]?.total || 0,
                inProgressCount: inProgressCount || 0,
                completedCount: completedCount || 0
            }
        });
    } catch (err) {
        console.error('❌ Super offer history stats error:', err);
        return res.status(500).json({ success: false, message: 'Failed to fetch stats' });
    }
});

router.post('/super-offer-history/list', adminAuth, async (req, res) => {
    try {
        const body = req.body || {};
        const { search, status, stepType, method, startDate, endDate } = body;
        const page = Math.max(1, parseInt(body.page, 10) || 1);
        const limit = Math.max(1, Math.min(100, parseInt(body.limit, 10) || 20));
        const zone = 'Asia/Kolkata';

        const conditions = [];

        // Method Filter
        if (method) {
            const mNum = parseInt(method, 10);
            if (!isNaN(mNum)) {
                conditions.push({
                    $or: [
                        { method: mNum },
                        { activeMethod: mNum },
                        { 'configSnapshot.activeMethod': mNum }
                    ]
                });
            }
        }

        // Status Filter
        if (status) {
            if (status === 'completed') {
                conditions.push({ status: { $in: ['completed', 'approved'] } });
            } else if (status === 'in_progress') {
                conditions.push({ status: { $in: ['in_progress', 'pending', 'pending_proof', 'pending_upload'] } });
            } else {
                conditions.push({ status: status });
            }
        }

        // Step Type Filter
        if (stepType) {
            if (stepType === 'usage') {
                conditions.push({ stepType: { $in: ['usage', 'daily_usage'] } });
            } else {
                conditions.push({ stepType: stepType });
            }
        }

        // Date range filter
        const dateCond = {};
        if (startDate) {
            const parsed = DateTime.fromISO(startDate, { zone });
            if (parsed.isValid) {
                dateCond.$gte = parsed.startOf('day').toJSDate();
            }
        }
        if (endDate) {
            const parsed = DateTime.fromISO(endDate, { zone });
            if (parsed.isValid) {
                dateCond.$lte = parsed.endOf('day').toJSDate();
            }
        }
        if (Object.keys(dateCond).length > 0) {
            conditions.push({
                $or: [
                    { completedAt: dateCond },
                    { installedAt: dateCond },
                    { createdAt: dateCond }
                ]
            });
        }

        // Search query
        if (search) {
            const sRegex = new RegExp(search.replace(/[^a-zA-Z0-9_@.-]/g, ''), 'i');
            conditions.push({
                $or: [
                    { userId: sRegex },
                    { userEmail: sRegex },
                    { packageName: new RegExp(search, 'i') },
                    { appName: new RegExp(search, 'i') },
                    { stepName: new RegExp(search, 'i') }
                ]
            });
        }

        const query = conditions.length > 1 ? { $and: conditions } : (conditions[0] || {});

        await connectMongo();

        const total = await SuperOfferHistory.countDocuments(query);
        const offset = (page - 1) * limit;
        const records = await SuperOfferHistory.find(query)
            .sort({ createdAt: -1, _id: -1 })
            .skip(offset)
            .limit(limit)
            .lean();

        const appDataDoc = await AppData.findOne({ key: 'appData' }).lean() || await AppData.findOne({}).lean();
        const globalActiveMethod = Number(appDataDoc?.config?.superOfferConfig?.activeMethod || 4);

        const enrichedRecords = records.map(r => {
            let m = r.method;
            if (!m || isNaN(m)) {
                if (r.configSnapshot && r.configSnapshot.activeMethod) {
                    m = Number(r.configSnapshot.activeMethod);
                } else if (r.stepType === 'screenshot' || r.proofImageUrl) {
                    m = 4;
                } else if (r.stepNumber > 2 || r.stepType === 'usage' || r.stepType === 'daily_usage') {
                    m = (r.configSnapshot?.screenshotVerificationEnabled === false) ? 3 : 4;
                } else if (r.stepNumber === 1 || r.stepType === 'install') {
                    if (r.isVerificationEnabled === false || r.configSnapshot?.superOfferVerificationEnabled === false) {
                        m = (r.configSnapshot?.installTask === false) ? 1 : 2;
                    } else if (r.configSnapshot?.screenshotVerificationEnabled === false) {
                        m = 3;
                    } else {
                        m = 4;
                    }
                } else {
                    m = globalActiveMethod;
                }
            }
            return { ...r, method: Number(m) || 4 };
        });

        const totalPages = Math.ceil(total / limit) || 1;

        return res.json({
            success: true,
            records: enrichedRecords,
            total,
            page,
            totalPages
        });
    } catch (err) {
        console.error('❌ Super offer history list error:', err);
        return res.status(500).json({ success: false, message: 'Failed to fetch super offer list' });
    }
});

router.post('/super-offer-history/update', adminAuth, checkPermission('superOfferHistory', 'superOffer', 'users'), async (req, res) => {
    try {
        const { id, appName, packageName, method, stepNumber, stepName, coins, usageMinutes, status, rejectionReason } = req.body || {};

        if (!id) {
            return res.status(400).json({ success: false, message: 'Record ID is required' });
        }

        await connectMongo();
        const record = await SuperOfferHistory.findById(id);
        if (!record) {
            return res.status(404).json({ success: false, message: 'Super Offer record not found' });
        }

        if (appName !== undefined) record.appName = appName;
        if (packageName !== undefined) record.packageName = packageName;
        if (method !== undefined) record.method = Number(method) || record.method;
        if (stepNumber !== undefined) record.stepNumber = Number(stepNumber) || record.stepNumber;
        if (stepName !== undefined) record.stepName = stepName;
        if (coins !== undefined) record.coins = Number(coins) || 0;
        if (usageMinutes !== undefined) record.usageMinutes = Number(usageMinutes) || 0;
        if (status !== undefined) {
            record.status = status;
            if (status === 'completed' || status === 'approved') {
                if (!record.completedAt) record.completedAt = new Date();
            }
        }
        if (rejectionReason !== undefined) record.rejectionReason = rejectionReason;
        record.updatedAt = new Date();

        await record.save();

        return res.json({
            success: true,
            message: 'Super Offer record updated successfully',
            record
        });
    } catch (err) {
        console.error('❌ Super offer history update error:', err);
        return res.status(500).json({ success: false, message: 'Failed to update record: ' + err.message });
    }
});

router.post('/super-offer-history/delete', adminAuth, checkPermission('superOfferHistory', 'superOffer', 'users'), async (req, res) => {
    try {
        const { ids } = req.body || {};
        if (!Array.isArray(ids) || ids.length === 0) {
            return res.status(400).json({ success: false, message: 'IDs array is required' });
        }

        await connectMongo();
        const result = await SuperOfferHistory.deleteMany({ _id: { $in: ids } });

        return res.json({
            success: true,
            message: `Successfully deleted ${result.deletedCount} Super Offer records`,
        });
    } catch (err) {
        console.error('❌ Super offer history delete error:', err);
        return res.status(500).json({ success: false, message: 'Failed to delete records' });
    }
});

// ====================== UNUSUAL ACTIVITY API ROUTES ======================

// Helper functions for unusual activity
function getTodayStartIST() {
    const now = new Date();
    const istDateStr = now.toLocaleDateString('en-CA', { timeZone: 'Asia/Kolkata' });
    return new Date(`${istDateStr}T00:00:00+05:30`);
}

function getWeekStartIST() {
    const now = new Date();
    const istOffset = 5.5 * 60 * 60 * 1000;
    const istTime = new Date(now.getTime() + (now.getTimezoneOffset() * 60000) + istOffset);
    istTime.setDate(istTime.getDate() - 7);
    istTime.setHours(0, 0, 0, 0);
    return istTime;
}

// GET unusual activity users list
router.get('/api/unusual-activity-users', adminAuth, checkPermission('unusualActivity'), async (req, res) => {
    try {
        await connectMongo();

        const { app, page = 1, limit = 20, type, dateRange = 'all' } = req.query;
        const skip = (parseInt(page) - 1) * parseInt(limit);

        const query = { appName: app };
        const weekStart = getWeekStartIST();
        const todayStart = getTodayStartIST();

        if (dateRange === 'today') {
            query.lastUpdated = { $gte: todayStart };
        } else if (dateRange === 'week') {
            query.lastUpdated = { $gte: weekStart };
        } else if (dateRange === 'blocked') {
            query.isBlocked = true;
        }

        if (type) {
            query['activities.type'] = type;
        }

        const [users, total, blockedCount, activeCount] = await Promise.all([
            SuspiciousActivity.find(query)
                .sort({ lastUpdated: -1 })
                .skip(skip)
                .limit(parseInt(limit))
                .lean(),
            SuspiciousActivity.countDocuments(query),
            SuspiciousActivity.countDocuments({ ...query, isBlocked: true }),
            SuspiciousActivity.countDocuments({ ...query, isBlocked: false }),
        ]);

        return res.json({
            success: true,
            users,
            total,
            stats: { total, blocked: blockedCount, active: activeCount },
        });
    } catch (err) {
        console.error('Error fetching unusual activity users:', err);
        return res.status(500).json({ success: false, message: 'Internal server error' });
    }
});

// GET unusual activity details
router.get('/api/unusual-activity-details', adminAuth, checkPermission('unusualActivity'), async (req, res) => {
    try {
        await connectMongo();

        const { app, userId } = req.query;

        if (!app || !userId) {
            return res.status(400).json({ success: false, message: 'app and userId required' });
        }

        const suspiciousData = await SuspiciousActivity.findOne({ appName: app, userId }).lean();
        const blockHistory = await BlockedHistory.find({ appName: app, userId })
            .sort({ blockedAt: -1 })
            .lean();

        let isBlocked = false;
        let payoutBlocked = false;
        let payoutBlockReason = '';
        let userEmail = '';

        try {
            const userDoc = await User.findOne({ userId });
            if (userDoc) {
                isBlocked = userDoc.isBlocked || false;
                payoutBlocked = userDoc.payoutBlocked || false;
                payoutBlockReason = userDoc.payoutBlockReason || '';
                userEmail = userDoc.email || '';
            }
        } catch (err) {
            console.warn('Error fetching user status:', err.message);
        }

        return res.json({
            success: true,
            suspiciousData: suspiciousData || { activities: [] },
            blockHistory,
            isBlocked,
            payoutBlocked,
            payoutBlockReason,
            email: userEmail,
        });
    } catch (err) {
        console.error('Error fetching unusual activity details:', err);
        return res.status(500).json({ success: false, message: 'Internal server error' });
    }
});

// POST block user from unusual activity
router.post('/api/block-user', adminAuth, checkPermission('unusualActivity'), async (req, res) => {
    try {
        await connectMongo();

        const { app, userId, reason, activities } = req.body;
        const adminEmail = req.admin?.email || 'admin';

        if (!app || !userId) {
            return res.status(400).json({ success: false, message: 'app and userId required' });
        }

        await User.updateOne({ userId }, {
            $set: {
                isBlocked: true,
                blockReason: reason || 'Unusual activity detected',
                blockUpdatedAt: new Date(),
            }
        });

        await BlockedHistory.create({
            appName: app,
            userId,
            blockedBy: adminEmail,
            reason: reason || 'Unusual activity detected',
            type: 'unusual_activity',
            activities: activities || [],
        });

        await SuspiciousActivity.findOneAndUpdate(
            { appName: app, userId },
            { isBlocked: true }
        );

        return res.json({ success: true, message: 'User blocked successfully' });
    } catch (err) {
        console.error('Error blocking user:', err);
        return res.status(500).json({ success: false, message: 'Internal server error' });
    }
});

// POST unblock user
router.post('/api/unblock-user', adminAuth, checkPermission('unusualActivity'), async (req, res) => {
    try {
        await connectMongo();

        const { app, userId } = req.body;

        if (!app || !userId) {
            return res.status(400).json({ success: false, message: 'app and userId required' });
        }

        await User.updateOne({ userId }, {
            $set: {
                isBlocked: false,
                blockReason: '',
                blockUpdatedAt: new Date(),
            }
        });

        await BlockedHistory.create({
            appName: app,
            userId,
            blockedBy: 'system',
            reason: 'User unblocked',
            type: 'manual',
            isActive: false,
        });

        await SuspiciousActivity.findOneAndUpdate(
            { appName: app, userId },
            { isBlocked: false }
        );

        return res.json({ success: true, message: 'User unblocked successfully' });
    } catch (err) {
        console.error('Error unblocking user:', err);
        return res.status(500).json({ success: false, message: 'Internal server error' });
    }
});

// DELETE remove user from unusual activity list
router.post('/api/delete-unusual-activity', adminAuth, checkPermission('unusualActivity'), async (req, res) => {
    try {
        await connectMongo();

        const { app, userId } = req.body;

        if (!app || !userId) {
            return res.status(400).json({ success: false, message: 'app and userId required' });
        }

        const deleted = await SuspiciousActivity.findOneAndDelete({ appName: app, userId });

        if (!deleted) {
            return res.status(404).json({ success: false, message: 'User not found in unusual activity list' });
        }

        return res.json({ success: true, message: 'User removed from unusual activity list' });
    } catch (err) {
        console.error('Error deleting unusual activity:', err);
        return res.status(500).json({ success: false, message: 'Internal server error' });
    }
});

// GET blocked history
router.get('/api/blocked-history', adminAuth, checkPermission('unusualActivity'), async (req, res) => {
    try {
        await connectMongo();

        const { app, userId } = req.query;

        if (!app || !userId) {
            return res.status(400).json({ success: false, message: 'app and userId required' });
        }

        const history = await BlockedHistory.find({ appName: app, userId })
            .sort({ blockedAt: -1 })
            .lean();

        return res.json({ success: true, history });
    } catch (err) {
        console.error('Error fetching blocked history:', err);
        return res.status(500).json({ success: false, message: 'Internal server error' });
    }
});

// POST block user payout from unusual activity
router.post('/api/unusual-activity/block-payout', adminAuth, checkPermission('unusualActivity'), async (req, res) => {
    try {
        await connectMongo();

        const { app, userId, block, reason } = req.body;
        const adminEmail = req.admin?.email || 'admin';

        if (!app || !userId) {
            return res.status(400).json({ success: false, message: 'app and userId required' });
        }

        await User.findOneAndUpdate(
            { userId },
            {
                $set: {
                    payoutBlocked: !!block,
                    payoutBlockReason: block ? (reason || 'Payout blocked by admin from unusual activity') : '',
                    payoutBlockUpdatedAt: new Date(),
                }
            }
        );

        // Log to BlockedHistory
        await BlockedHistory.create({
            appName: app,
            userId,
            blockedBy: adminEmail,
            reason: block ? (reason || 'Payout blocked from unusual activity') : 'Payout unblocked',
            type: 'manual',
            isActive: !!block,
        });

        return res.json({ success: true, message: `Payout ${block ? 'blocked' : 'unblocked'} successfully` });
    } catch (err) {
        console.error('Error updating payout block status:', err);
        return res.status(500).json({ success: false, message: 'Internal server error' });
    }
});

// GET raw logs for a specific activity type
router.get('/api/unusual-activity-logs', adminAuth, checkPermission('unusualActivity'), async (req, res) => {
    try {
        await connectMongo();

        const { app, userId, type } = req.query;
        if (!app || !userId || !type) {
            return res.status(400).json({ success: false, message: 'app, userId and type required' });
        }

        let logs = [];
        const todayStart = getTodayStartIST();
        const twentyFourHoursAgo = new Date(Date.now() - 24 * 60 * 60 * 1000);

        if (type === 'read_earn') {
            const rawLogs = await ReadEarnLogs.find({
                appName: app,
                userId,
                createdAt: { $gte: twentyFourHoursAgo }
            }).sort({ createdAt: -1 }).lean();

            logs = rawLogs.map(l => ({
                title: l.url || 'Read & Earn Offer',
                payout: l.payout || 0,
                coins: Math.round((l.payout || 0) * 100),
                timestamp: l.createdAt,
            }));
        } else if (type === 'watch_earn') {
            const rawLogs = await PostbackLogs.find({
                appName: app,
                userId,
                offerType: 'WatchEarn',
                completedAt: { $gte: todayStart }
            }).sort({ completedAt: -1 }).lean();

            logs = rawLogs.map(l => ({
                title: l.payload?.offerName || l.offerId || 'Watch & Earn Video',
                payout: l.payout || 0,
                coins: Math.round((l.payout || 0) * 100),
                timestamp: l.completedAt,
            }));
        } else if (type === 'daily_task') {
            const rawLogs = await PostbackLogs.find({
                appName: app,
                userId,
                offerType: 'DailyTask',
                completedAt: { $gte: todayStart }
            }).sort({ completedAt: -1 }).lean();

            const DailyTask = require('../admin/models/dailyTask');
            const tasks = await DailyTask.find({ offerType: 'DailyTask' }).select('offerId offerName').lean();
            const taskMap = {};
            for (const t of tasks) {
                taskMap[t.offerId] = t;
            }

            logs = rawLogs.map(l => ({
                title: taskMap[l.offerId]?.offerName || l.payload?.offerName || l.offerId || 'Daily Task',
                payout: l.payout || 0,
                coins: Math.round((l.payout || 0) * 100),
                timestamp: l.completedAt,
            }));
        } else if (type === 'play_games') {
            const rawLogs = await GamePlayLogs.find({
                userId
            }).sort({ playedAt: -1 }).lean();

            const PlayGames = require('../admin/models/playGames');
            const games = await PlayGames.find({}).lean();
            const gameMap = {};
            for (const g of games) {
                gameMap[String(g._id)] = g;
            }

            logs = rawLogs.map(l => {
                const gameObj = gameMap[String(l.offerId)];
                const payout = gameObj ? (gameObj.payout || 0) : 0;
                return {
                    title: gameObj ? gameObj.offerName : 'Game Play',
                    payout: payout,
                    coins: Math.round(payout * 100),
                    timestamp: l.playedAt || l.createdAt,
                };
            });
        } else if (type === 'withdrawal') {
            await connectMongo();
            const records = await PayoutRecord.find({
                appName: app,
                userId,
                status: 'success',
                createdAt: { $gte: todayStart }
            }).lean();

            records.forEach(data => {
                logs.push({
                    title: `Withdrawal (${data.methodName || 'N/A'})`,
                    payout: data.amount || 0,
                    coins: data.coins || 0,
                    timestamp: data.createdAt || data.timestamp || new Date(),
                });
            });

            logs.sort((a, b) => b.timestamp - a.timestamp);
        }

        return res.json({
            success: true,
            logs
        });
    } catch (err) {
        console.error('Error fetching unusual activity logs:', err);
        return res.status(500).json({ success: false, message: 'Internal server error' });
    }
});

router.post('/api/trigger-scan', adminAuth, checkPermission('unusualActivity'), async (req, res) => {
    try {
        await connectMongo();

        const firebaseServices = await FirebaseService.find(
            {},
            { _id: 0, appName: 1, serviceAccount: 1 }
        );

        const todayStart = getTodayStartIST();
        const todayKey = DateTime.now().setZone('Asia/Kolkata').toFormat('yyyy-MM-dd');
        let totalScanned = 0;

        for (const service of firebaseServices) {
            const { appName, serviceAccount } = service;
            if (!appName || !serviceAccount) continue;

            try {
                await connectMongo();
                const appDataDoc = await AppData.findOne({ appName }).lean();
                const appData = appDataDoc || {};

                // a) Read & Earn logs (last 24h)
                const twentyFourHoursAgo = new Date(Date.now() - 24 * 60 * 60 * 1000);
                const readEarnUsers = await ReadEarnLogs.distinct('userId', {
                    appName,
                    createdAt: { $gte: twentyFourHoursAgo }
                });
                readEarnUsers.forEach(id => activeUserIds.add(id));

                // b) Watch & Earn / Daily Task completions (today)
                const postbackUsers = await PostbackLogs.distinct('userId', {
                    appName,
                    completedAt: { $gte: todayStart }
                });
                postbackUsers.forEach(id => activeUserIds.add(id));

                // c) Game Play logs (today)
                let gamePlayUsers = [];
                try {
                    gamePlayUsers = await GamePlayLogs.distinct('userId', {
                        dayKey: todayKey
                    });
                } catch (e) { }
                gamePlayUsers.forEach(id => activeUserIds.add(id));



                // e) Users with withdrawals today
                try {
                    const withdrawalsMongo = await PayoutRecord.find({
                        appName,
                        status: 'success',
                        createdAt: { $gte: todayStart }
                    }).lean();
                    withdrawalsMongo.forEach(doc => {
                        if (doc.userId) activeUserIds.add(doc.userId);
                    });
                } catch (wErr) { }

                const candidateIds = Array.from(activeUserIds).filter(Boolean);
                console.log(`Scanning ${candidateIds.length} active/potential abusers for app: ${appName}`);
                totalScanned += candidateIds.length;

                // Load static configurations once outside the user loop
                const games = await PlayGames.find({ enabled: true }).lean();
                const tasks = await DailyTask.find({ offerType: 'DailyTask' }).select('offerId offerName dailyReset').lean();
                const taskMap = {};
                for (const task of tasks) {
                    taskMap[task.offerId] = task;
                }
                const readEarnConfig = await ReadEarn.findOne({}).sort({ updatedAt: -1 }).lean();
                const readEarnLimit = readEarnConfig ? (readEarnConfig.limits || 5) : 5;

                // Get currently flagged suspicious userIds to avoid redundant findOneAndDelete operations
                const existingSuspicious = await SuspiciousActivity.distinct('userId', { appName });
                const existingSuspiciousSet = new Set(existingSuspicious);

                let userDocsMap = {};
                if (candidateIds.length > 0) {
                    try {
                        const usersList = await User.find({ userId: { $in: candidateIds } }).lean();
                        usersList.forEach(u => {
                            userDocsMap[u.userId] = u;
                        });
                    } catch (fsErr) {
                        console.error("Error fetching user documents in bulk:", fsErr);
                    }
                }

                // Bulk query and count successful payouts for today in MongoDB
                const payoutCounts = {};
                if (candidateIds.length > 0) {
                    try {
                        const agg = await PayoutRecord.aggregate([
                            {
                                $match: {
                                    appName,
                                    userId: { $in: candidateIds },
                                    status: 'success',
                                    createdAt: { $gte: todayStart }
                                }
                            },
                            {
                                $group: {
                                    _id: '$userId',
                                    count: { $sum: 1 }
                                }
                            }
                        ]);
                        for (const item of agg) {
                            payoutCounts[item._id] = item.count;
                        }
                    } catch (mErr) {
                        console.error('🔥 Failed to aggregate PayoutRecord counts in MongoDB:', mErr);
                    }
                }

                // Cache game play logs, read logs and postback logs for candidates in bulk to reduce DB queries!
                const bulkWatchEarnLogs = await PostbackLogs.find({
                    appName,
                    userId: { $in: candidateIds },
                    offerType: 'WatchEarn',
                    completedAt: { $gte: todayStart }
                }).lean();

                const bulkDailyTaskLogs = await PostbackLogs.find({
                    appName,
                    userId: { $in: candidateIds },
                    offerType: 'DailyTask'
                }).sort({ completedAt: -1 }).lean();

                const bulkReadEarnLogs = await ReadEarnLogs.find({
                    appName,
                    userId: { $in: candidateIds },
                    createdAt: { $gte: twentyFourHoursAgo }
                }).lean();

                let bulkGamePlayLogs = [];
                try {
                    bulkGamePlayLogs = await GamePlayLogs.find({
                        userId: { $in: candidateIds }
                    }).lean();
                } catch (err) { }

                for (const userId of candidateIds) {
                    const userData = userDocsMap[userId];
                    if (!userData) continue;

                    const email = userData.email || '';
                    const allActivities = [];



                    // 3. Watch & Earn - Same offer multiple times today
                    const watchEarnLogs = bulkWatchEarnLogs.filter(log => log.userId === userId);
                    const watchEarnCounts = {};
                    for (const log of watchEarnLogs) {
                        if (!watchEarnCounts[log.offerId]) {
                            watchEarnCounts[log.offerId] = {
                                count: 0,
                                offerName: log.payload?.offerName || log.offerId,
                                payoutSum: 0
                            };
                        }
                        watchEarnCounts[log.offerId].count++;
                        watchEarnCounts[log.offerId].payoutSum += (Number(log.payout) || 1);
                    }
                    for (const [offerId, data] of Object.entries(watchEarnCounts)) {
                        if (data.count > 1) {
                            allActivities.push({
                                type: 'watch_earn',
                                details: `Watch & Earn offer '${data.offerName}' completed ${data.count} times today`,
                                coinValue: Math.round(data.payoutSum * 100),
                                detectedAt: new Date(),
                            });
                        }
                    }

                    // 4. Daily Task Exploit
                    const dailyTaskLogs = bulkDailyTaskLogs.filter(log => log.userId === userId);
                    const completionMap = {};
                    for (const log of dailyTaskLogs) {
                        const key = log.eventId ? `${log.offerId}:${log.eventId}` : log.offerId;
                        if (!completionMap[key]) {
                            completionMap[key] = {
                                offerId: log.offerId,
                                offerName: taskMap[log.offerId]?.offerName || log.offerId,
                                dailyReset: taskMap[log.offerId]?.dailyReset || false,
                                count: 0,
                                lastCompletedAt: null,
                                payoutSum: 0
                            };
                        }
                        completionMap[key].count++;
                        completionMap[key].payoutSum += (Number(log.payout) || 1);
                        if (!completionMap[key].lastCompletedAt || log.completedAt > completionMap[key].lastCompletedAt) {
                            completionMap[key].lastCompletedAt = log.completedAt;
                        }
                    }
                    for (const [key, data] of Object.entries(completionMap)) {
                        const isOneTimeTask = data.dailyReset === false;
                        const completedMultipleTimes = data.count > 1;
                        const completedToday = data.lastCompletedAt && data.lastCompletedAt >= todayStart;

                        if (isOneTimeTask && completedMultipleTimes) {
                            allActivities.push({
                                type: 'daily_task',
                                details: `One-time task '${data.offerName}' completed ${data.count} times`,
                                coinValue: Math.round(data.payoutSum * 100),
                                detectedAt: new Date(),
                            });
                        } else if (completedToday && completedMultipleTimes) {
                            allActivities.push({
                                type: 'daily_task',
                                details: `Task '${data.offerName}' completed ${data.count} times today`,
                                coinValue: Math.round(data.payoutSum * 100),
                                detectedAt: new Date(),
                            });
                        }
                    }

                    // 5. Play Games Exploit
                    for (const game of games) {
                        const gameId = String(game._id);
                        const userPlayLogs = bulkGamePlayLogs.filter(log => log.userId === userId && log.offerId === gameId);

                        if (game.maxPlaysPerUser > 0 && userPlayLogs.length > game.maxPlaysPerUser) {
                            allActivities.push({
                                type: 'play_games',
                                details: `Game '${game.offerName}': ${userPlayLogs.length} plays (lifetime limit: ${game.maxPlaysPerUser})`,
                                coinValue: userPlayLogs.length * (game.payout || 0) * 100,
                                detectedAt: new Date(),
                            });
                        }

                        if (game.dailyEnabled && game.maxPlaysPerDay > 0) {
                            const todayLogs = userPlayLogs.filter(log => log.dayKey === todayKey);
                            if (todayLogs.length > game.maxPlaysPerDay) {
                                allActivities.push({
                                    type: 'play_games',
                                    details: `Game '${game.offerName}': ${todayLogs.length} plays today (daily limit: ${game.maxPlaysPerDay})`,
                                    coinValue: todayLogs.length * (game.payout || 0) * 100,
                                    detectedAt: new Date(),
                                });
                            }
                        }
                    }

                    // 6. Read & Earn Exploit
                    const userReadLogs = bulkReadEarnLogs.filter(log => log.userId === userId);
                    const readLogs = userReadLogs.length;
                    if (readLogs > readEarnLimit) {
                        const totalCoins = userReadLogs.reduce((sum, log) => sum + Math.round((Number(log.payout) || 1) * 100), 0);
                        allActivities.push({
                            type: 'read_earn',
                            details: `Completed ${readLogs} Read & Earn offers in 24h (limit: ${readEarnLimit})`,
                            coinValue: totalCoins,
                            detectedAt: new Date(),
                        });
                    }

                    // 7. Withdrawal Exploit
                    const dailyMaxPayout = appData.dailyMaxPayout !== undefined ? appData.dailyMaxPayout : 0;
                    const count = payoutCounts[userId] || 0;
                    if (count > dailyMaxPayout) {
                        allActivities.push({
                            type: 'withdrawal',
                            details: `${count} successful withdrawals today (limit: ${dailyMaxPayout})`,
                            coinValue: 0,
                            detectedAt: new Date(),
                        });
                    }

                    if (allActivities.length > 0) {
                        await SuspiciousActivity.findOneAndUpdate(
                            { appName, userId },
                            {
                                appName,
                                userId,
                                email,
                                activities: allActivities,
                                lastUpdated: new Date(),
                                isBlocked: userData.blocked || false,
                            },
                            { upsert: true, returnDocument: 'after' }
                        );
                    } else if (existingSuspiciousSet.has(userId)) {
                        // If they were previously suspicious and are no longer suspicious (e.g. limit reset), clean them from list
                        await SuspiciousActivity.findOneAndDelete({ appName, userId });
                    }
                }

                console.log(`Scan completed for app: ${appName}`);
            } catch (err) {
                console.error(`Error scanning app ${appName}:`, err);
            }
        }

        console.log(`All scans completed. Total active users scanned: ${totalScanned}`);
        return res.json({ success: true, message: `Scan completed! ${totalScanned} active users scanned.` });
    } catch (err) {
        console.error('Error triggering scan:', err);
        return res.status(500).json({ success: false, message: 'Internal server error: ' + err.message });
    }
});

// ==========================================
// TASK PERFORMANCE DASHBOARD ROUTES
// ==========================================

// 1. RENDER TASK PERFORMANCE SCREEN
router.get('/task-performance', adminAuth, checkPermission('taskPerformance', 'dashboard'), async (req, res) => {
    try {
        const { name, email } = req.admin;
        const firebaseServices = req.firebaseServices;

        res.render('task-performance', {
            name,
            email,
            photo: name.split(' ').map(part => part[0]).join('').toUpperCase(),
            firebaseServices,
            activePage: 'task-performance'
        });
    } catch (err) {
        console.error('🔥 Error rendering task performance view:', err);
        res.status(500).send('Internal Server Error');
    }
});

function roundTaskCoins(value) {
    return Math.round((Number(value) || 0) * 100) / 100;
}

function normalizeTaskPerformanceProvider(docOrProvider, rawOrderId, rawReason) {
    const isObj = Boolean(docOrProvider && typeof docOrProvider === 'object');
    const p = String((isObj ? docOrProvider.provider : docOrProvider) || '').trim();
    const orderId = String((isObj ? docOrProvider.orderId : rawOrderId) || '').trim();
    const rsnVal = isObj ? docOrProvider.reason : rawReason;
    const reason = (rsnVal !== null && rsnVal !== undefined && rsnVal !== 'null' && rsnVal !== 'undefined')
        ? String(rsnVal).trim()
        : '';

    if (!p && !orderId) return 'Unknown';
    if (isBonusProvider(p)) return null;
    if (/deducted\s*by\s*admin|battle\s*refund|battle\s*spend|battle\s*free\s*join|gem\s*refund|super\s*offer\s*unlock|game\s*gems|app\s*install\s*gems|rejected|invalid|task\s*incomplete|coins\s*deducted/i.test(p)) {
        return null;
    }

    // Rewards credited via External API Integration (/credit-coins or /integrations/credit-coins always set non-empty reason)
    const isApiCredit = Boolean(reason) || /^CBK_|^txn_credit_/i.test(orderId);

    if (isApiCredit) {
        if (/super\s*offer/i.test(p)) {
            return 'Super Offer (API Integration)';
        }
        let baseName = p.split(':')[0].split(/\s+-\s+/)[0].replace(/\([^)]*\)\s*$/, '').trim();
        if (!baseName || /^coins?\s*credited$/i.test(baseName)) {
            return 'API Integration';
        }
        if (/^(internal\s*offer|daily\s*tasks?)$/i.test(baseName)) {
            baseName = 'Daily Task';
        }
        return /\(api integration\)$/i.test(baseName) ? baseName : `${baseName} (API Integration)`;
    }

    if (/super\s*offer/i.test(p)) {
        return 'Super Offer';
    }

    // Distinguish Admin UI Daily Tasks ('InternalOffer') vs API Integration Tasks ('DailyTask' / custom provider)
    if (/^daily_task_/i.test(orderId)) {
        if (/^internal\s*offer$/i.test(p) || p === 'Daily Task' || p === 'Daily Tasks') {
            return 'Daily Task';
        }
        if (/^dailytask$/i.test(p)) {
            return 'Daily Task (API Integration)';
        }
        return /\(api integration\)$/i.test(p) ? p : `${p} (API Integration)`;
    }

    if (/^(internal\s*offer|daily\s*task|daily\s*tasks)$/i.test(p)) {
        return p === 'DailyTask' ? 'Daily Task (API Integration)' : 'Daily Task';
    }

    return p || 'Unknown';
}

async function buildTaskPerformanceAppFilter(req, selectedApp) {
    const target = String(selectedApp || '').trim().toLowerCase();
    if (!target) return {};

    const services = (Array.isArray(req?.firebaseServices) && req.firebaseServices.length > 0)
        ? req.firebaseServices
        : await FirebaseService.find({}).select('appName displayName').lean();

    const otherAppKeys = [];
    (services || []).forEach(svc => {
        const svcApp = String(svc?.appName || '').trim();
        const svcDisplay = String(svc?.displayName || '').trim();
        if (svcApp && svcApp.toLowerCase() !== target) {
            otherAppKeys.push(svcApp);
            if (svcDisplay) otherAppKeys.push(svcDisplay);
        }
    });

    if (otherAppKeys.length === 0) {
        return {};
    }
    return { appName: { $nin: otherAppKeys } };
}

async function getTaskPerformancePromoterExclusions() {
    const excludedUserIds = new Set();
    const excludedRefKeys = new Set(['Google Ads', 'Organic', 'Welcome', 'Direct', 'None', 'null', 'undefined']);

    try {
        const promoterDocs = await Promoter.find({}).select('userId').lean();
        const rawPromoterUids = [...new Set(
            promoterDocs.map(p => String(p.userId || '').trim()).filter(Boolean)
        )];
        rawPromoterUids.forEach(uid => {
            excludedUserIds.add(uid);
            excludedRefKeys.add(uid);
        });

        const promoterUsers = await User.find({
            $or: [
                ...(rawPromoterUids.length > 0 ? [{ userId: { $in: rawPromoterUids } }] : []),
                { isPromoter: true },
                { userId: /^creator_/i },
                { email: /@creator\.zodplaygames\.com$/i }
            ]
        }).select('userId uid referralCode referCode').lean();

        promoterUsers.forEach(pu => {
            [pu.userId, pu.uid].forEach(idVal => {
                const uid = String(idVal || '').trim();
                if (uid) {
                    excludedUserIds.add(uid);
                    excludedRefKeys.add(uid);
                }
            });
            [pu.referralCode, pu.referCode].forEach(codeVal => {
                const code = String(codeVal || '').trim();
                if (code) excludedRefKeys.add(code);
            });
        });
    } catch (err) {
        console.error('⚠️ Task performance promoter exclusion warning:', err);
    }

    return { excludedUserIds, excludedRefKeys };
}

// 2. FETCH AGGREGATED TASK PERFORMANCE STATS & GRAPH
router.post('/api/task-performance/stats', adminAuth, checkPermission('taskPerformance', 'dashboard'), async (req, res) => {
    try {
        const app = String(req.body?.app || '').trim();
        const range = String(req.body?.range || 'today').trim();
        const startDate = String(req.body?.startDate || '').trim();
        const endDate = String(req.body?.endDate || '').trim();

        if (!app) {
            return res.status(400).json({ success: false, message: 'app param required' });
        }

        const dbState = await getFirestoreForApp(req, app);
        if (!dbState.ok) {
            return res.status(dbState.status).json({ success: false, message: dbState.message });
        }

        let start = null, end = null;
        if (range !== 'lifetime') {
            const bounds = rangeToDates(range, startDate, endDate);
            start = bounds.start;
            end = bounds.end;
            if (!start || !end) {
                return res.status(400).json({ success: false, message: 'Invalid range filters' });
            }
        }

        await connectMongo();

        const appFilter = await buildTaskPerformanceAppFilter(req, app);
        const mongoQuery = {
            ...appFilter,
            coins: { $gt: 0 }
        };
        if (start || end) {
            mongoQuery.timestamp = {};
            if (start) mongoQuery.timestamp.$gte = start;
            if (end) mongoQuery.timestamp.$lte = end;
        }

        const rewardsMongo = await RewardHistory.find(mongoQuery)
            .select('provider orderId transId reason coins userId timestamp createdAt')
            .lean();

        // Build IST-aligned daily buckets for graph data
        const istZone = 'Asia/Kolkata';
        const nowIST = DateTime.now().setZone(istZone);
        let bucketStartIST = range === 'lifetime'
            ? nowIST.minus({ days: 29 }).startOf('day')
            : DateTime.fromJSDate(start, { zone: istZone }).startOf('day');
        const bucketEndIST = range === 'lifetime'
            ? nowIST.endOf('day')
            : DateTime.fromJSDate(end, { zone: istZone }).endOf('day');

        let totalBucketDays = Math.floor(bucketEndIST.diff(bucketStartIST, 'days').days) + 1;
        if (totalBucketDays > 90) {
            bucketStartIST = bucketEndIST.minus({ days: 89 }).startOf('day');
            totalBucketDays = 90;
        }

        const graphData = [];
        for (let i = 0; i < totalBucketDays; i++) {
            const d = bucketStartIST.plus({ days: i });
            graphData.push({
                label: d.toFormat('dd LLL'),
                coins: 0
            });
        }
        const firstBucketStartMs = bucketStartIST.toMillis();
        const lastBucketEndMs = bucketEndIST.toMillis();
        const dayMs = 24 * 60 * 60 * 1000;

        const tasksMap = {};
        let totalCoins = 0;
        let totalCompletions = 0;
        const activeEarners = new Set();

        rewardsMongo.forEach(data => {
            const coins = Number(data.coins) || 0;
            if (coins <= 0) return;

            const provider = normalizeTaskPerformanceProvider(data);
            if (!provider) return;

            const userId = data.userId ? String(data.userId).trim() : '';

            if (!tasksMap[provider]) {
                tasksMap[provider] = {
                    provider,
                    coins: 0,
                    count: 0
                };
            }

            tasksMap[provider].coins += coins;
            tasksMap[provider].count += 1;

            totalCoins += coins;
            totalCompletions += 1;
            if (userId) {
                activeEarners.add(userId);
            }

            const rawTs = data.timestamp || data.createdAt;
            if (rawTs && graphData.length > 0) {
                const tsMs = new Date(rawTs).getTime();
                if (Number.isFinite(tsMs) && tsMs >= firstBucketStartMs && tsMs <= lastBucketEndMs) {
                    const idx = Math.floor((tsMs - firstBucketStartMs) / dayMs);
                    if (idx >= 0 && idx < graphData.length) {
                        graphData[idx].coins += coins;
                    }
                }
            }
        });

        const conversionRate = await getAppConversionRate();
        const roundedTotalCoins = roundTaskCoins(totalCoins);
        const tasksResult = Object.values(tasksMap).map(task => {
            const cleanCoins = roundTaskCoins(task.coins);
            return {
                provider: task.provider,
                coins: cleanCoins,
                count: task.count,
                coinsInRs: Number((cleanCoins / conversionRate).toFixed(2))
            };
        }).sort((a, b) => b.coins - a.coins);

        graphData.forEach(point => {
            point.coins = roundTaskCoins(point.coins);
        });

        return res.json({
            success: true,
            conversionRate,
            totalCoins: roundedTotalCoins,
            totalCompletions,
            activeEarners: activeEarners.size,
            revenueInRs: Number((roundedTotalCoins / conversionRate).toFixed(2)),
            tasks: tasksResult,
            graphData
        });
    } catch (err) {
        console.error('🔥 Error fetching task stats:', err);
        return res.status(500).json({ success: false, message: 'Internal server error' });
    }
});

// 3. FETCH LIVE APP LEADERBOARD
router.get('/api/task-performance/leaderboard', adminAuth, checkPermission('taskPerformance', 'dashboard'), async (req, res) => {
    try {
        const app = String(req.query?.app || '').trim();
        const range = String(req.query?.range || 'today').trim();
        const startDate = String(req.query?.startDate || '').trim();
        const endDate = String(req.query?.endDate || '').trim();

        if (!app) {
            return res.status(400).json({ success: false, message: 'app param required' });
        }

        const tz = 'Asia/Kolkata';
        let start = null, end = null;
        if (range !== 'lifetime') {
            const bounds = rangeToDates(range, startDate, endDate);
            start = bounds.start;
            end = bounds.end;

            if (!start && startDate) {
                const s = DateTime.fromISO(startDate, { zone: tz });
                if (s.isValid) start = s.startOf('day').toJSDate();
            }
            if (!end && endDate) {
                const e = DateTime.fromISO(endDate, { zone: tz });
                if (e.isValid) end = e.endOf('day').toJSDate();
            }
        }

        await connectMongo();
        let coinsToppers = [];
        let referralToppers = [];

        const [appFilter, { excludedUserIds, excludedRefKeys }] = await Promise.all([
            buildTaskPerformanceAppFilter(req, app),
            getTaskPerformancePromoterExclusions()
        ]);

        // 1. DYNAMIC COINS LEADERBOARD (Real Task Coins Only, Excluding Promoters & Bonuses)
        const rewardDateFilter = {};
        if (start || end) {
            rewardDateFilter.timestamp = {};
            if (start) rewardDateFilter.timestamp.$gte = start;
            if (end) rewardDateFilter.timestamp.$lte = end;
        }

        const rewardsMongo = await RewardHistory.find({
            ...appFilter,
            ...rewardDateFilter,
            coins: { $gt: 0 }
        }).select('userId coins provider orderId transId reason').lean();

        const userCoinsMap = {};
        rewardsMongo.forEach(d => {
            const userId = String(d.userId || '').trim();
            if (!userId || excludedUserIds.has(userId) || /^creator_/i.test(userId)) return;

            const coins = Number(d.coins) || 0;
            if (coins <= 0) return;

            const provider = normalizeTaskPerformanceProvider(d);
            if (!provider) return;

            if (!userCoinsMap[userId]) {
                userCoinsMap[userId] = {
                    userId,
                    totalCoins: 0
                };
            }
            userCoinsMap[userId].totalCoins += coins;
        });

        const candidateCoinsToppers = Object.values(userCoinsMap)
            .sort((a, b) => b.totalCoins - a.totalCoins)
            .slice(0, 60);

        if (candidateCoinsToppers.length > 0) {
            const userIds = candidateCoinsToppers.map(t => t.userId);
            const dbUsers = await User.find({
                $or: [
                    { userId: { $in: userIds } },
                    { uid: { $in: userIds } }
                ]
            }).select('userId uid displayName name photoUrl email isPromoter isBlocked account_deleted').lean();

            const usersDataMap = {};
            dbUsers.forEach(uDoc => {
                if (uDoc.userId) usersDataMap[String(uDoc.userId).trim()] = uDoc;
                if (uDoc.uid) usersDataMap[String(uDoc.uid).trim()] = uDoc;
            });

            for (const t of candidateCoinsToppers) {
                const uData = usersDataMap[t.userId];
                if (uData) {
                    if (
                        uData.isPromoter === true ||
                        uData.isBlocked === true ||
                        uData.account_deleted === true ||
                        /@creator\.zodplaygames\.com$/i.test(String(uData.email || ''))
                    ) {
                        continue;
                    }
                }
                coinsToppers.push({
                    userId: t.userId,
                    name: uData?.displayName || uData?.name || ('User ' + String(t.userId).slice(-4)),
                    photoUrl: uData?.photoUrl || '',
                    totalCoins: roundTaskCoins(t.totalCoins)
                });
                if (coinsToppers.length >= 20) break;
            }
        }

        // 2. DYNAMIC REFERRALS LEADERBOARD (Excluding Promoters & Non-User Attribution Tags)
        const excludedRefList = Array.from(excludedRefKeys);
        const refMatch = {
            referredBy: {
                $exists: true,
                $type: 'string',
                $nin: ['', ...excludedRefList],
                $not: /^https?:\/\/|^creator_/i
            },
            isGuest: { $ne: true },
            isAnonymous: { $ne: true },
            isBlocked: { $ne: true },
            account_deleted: { $ne: true }
        };
        if (start || end) {
            refMatch.createdAt = {};
            if (start) refMatch.createdAt.$gte = start;
            if (end) refMatch.createdAt.$lte = end;
        }

        const refCounts = await User.aggregate([
            { $match: refMatch },
            { $group: { _id: '$referredBy', count: { $sum: 1 } } },
            { $sort: { count: -1 } },
            { $limit: 100 }
        ]);

        if (refCounts.length > 0) {
            const refKeys = refCounts.map(r => String(r._id || '').trim()).filter(Boolean);
            const referrerUsers = await User.find({
                $or: [
                    { userId: { $in: refKeys } },
                    { uid: { $in: refKeys } },
                    { referralCode: { $in: refKeys } },
                    { referCode: { $in: refKeys } }
                ],
                isPromoter: { $ne: true },
                isBlocked: { $ne: true },
                account_deleted: { $ne: true },
                userId: { $not: /^creator_/i },
                email: { $not: /@creator\.zodplaygames\.com$/i }
            }).select('userId uid referralCode referCode displayName name photoUrl').lean();

            const userMapByRef = new Map();
            referrerUsers.forEach(u => {
                const canonicalUid = String(u.userId || u.uid || '').trim();
                if (!canonicalUid || excludedUserIds.has(canonicalUid)) return;
                if (u.userId) userMapByRef.set(String(u.userId).trim(), u);
                if (u.uid) userMapByRef.set(String(u.uid).trim(), u);
                if (u.referralCode) userMapByRef.set(String(u.referralCode).trim(), u);
                if (u.referCode) userMapByRef.set(String(u.referCode).trim(), u);
            });

            const mergedReferrers = new Map();
            refCounts.forEach(item => {
                const key = String(item._id || '').trim();
                if (!key || excludedRefKeys.has(key)) return;
                const u = userMapByRef.get(key);
                if (!u) return;

                const canonicalUid = String(u.userId || u.uid || '').trim();
                if (!canonicalUid || excludedUserIds.has(canonicalUid)) return;

                const existing = mergedReferrers.get(canonicalUid);
                if (existing) {
                    existing.totalReferrals += Number(item.count) || 0;
                } else {
                    mergedReferrers.set(canonicalUid, {
                        userId: canonicalUid,
                        name: u.displayName || u.name || ('User ' + canonicalUid.slice(-6)),
                        photoUrl: u.photoUrl || '',
                        totalReferrals: Number(item.count) || 0
                    });
                }
            });

            referralToppers = Array.from(mergedReferrers.values())
                .sort((a, b) => b.totalReferrals - a.totalReferrals)
                .slice(0, 20);
        }

        const conversionRate = await getAppConversionRate();

        return res.json({
            success: true,
            conversionRate,
            coinsToppers,
            referralToppers
        });
    } catch (err) {
        console.error('🔥 Leaderboard fetch error:', err);
        return res.status(500).json({ success: false, message: 'Internal server error' });
    }
});

// 4. FETCH USER TASK-WISE EARNINGS BREAKDOWN
router.get('/api/task-performance/user-breakdown', adminAuth, checkPermission('taskPerformance', 'dashboard'), async (req, res) => {
    try {
        const app = String(req.query?.app || '').trim();
        const userId = String(req.query?.userId || '').trim();
        const range = String(req.query?.range || 'lifetime').trim();
        const startDate = String(req.query?.startDate || '').trim();
        const endDate = String(req.query?.endDate || '').trim();

        if (!userId) {
            return res.status(400).json({ success: false, message: 'userId is required' });
        }

        await connectMongo();
        const userSnap = await User.findOne({
            $or: [
                { userId: userId },
                { uid: userId }
            ]
        }).lean();

        const userData = userSnap || {};

        // Parse date filters based on the selected range
        let start = null, end = null;
        if (range !== 'lifetime') {
            const bounds = rangeToDates(range, startDate, endDate);
            start = bounds.start;
            end = bounds.end;
        }

        if (!start && startDate && range !== 'lifetime') {
            const parsed = DateTime.fromISO(startDate, { zone: 'Asia/Kolkata' });
            if (parsed.isValid) start = parsed.startOf('day').toJSDate();
        }
        if (!end && endDate && range !== 'lifetime') {
            const parsed = DateTime.fromISO(endDate, { zone: 'Asia/Kolkata' });
            if (parsed.isValid) end = parsed.endOf('day').toJSDate();
        }

        const appFilter = await buildTaskPerformanceAppFilter(req, app);
        const baseConditions = [
            { coins: { $gt: 0 } },
            {
                $or: [
                    { userId: userId },
                    { uid: userId }
                ]
            }
        ];
        if (Object.keys(appFilter).length > 0) {
            baseConditions.push(appFilter);
        }

        const rangeConditions = [...baseConditions];
        if (start || end) {
            const dFilter = {};
            if (start) dFilter.$gte = start;
            if (end) dFilter.$lte = end;
            rangeConditions.push({
                $or: [
                    { timestamp: dFilter },
                    { createdAt: dFilter }
                ]
            });
        }

        const filterValidTaskDocs = (docs) => (docs || []).filter(doc => {
            const coins = Number(doc.coins) || 0;
            if (coins <= 0) return false;
            return Boolean(normalizeTaskPerformanceProvider(doc));
        });

        let rewardsMongo = filterValidTaskDocs(await RewardHistory.find({
            $and: rangeConditions
        }).sort({ timestamp: -1, createdAt: -1 }).lean());

        let isLifetimeFallback = false;
        // If range was filtered but no valid tasks were found in that window, fallback to all-time task records
        if (rewardsMongo.length === 0 && (start || end)) {
            const allRewards = filterValidTaskDocs(await RewardHistory.find({
                $and: baseConditions
            }).sort({ timestamp: -1, createdAt: -1 }).lean());

            if (allRewards.length > 0) {
                rewardsMongo = allRewards;
                isLifetimeFallback = true;
            }
        }

        const breakdownMap = {};
        let totalRangeCoins = 0;
        let totalTasksCount = 0;

        rewardsMongo.forEach(data => {
            const normalizedProvider = normalizeTaskPerformanceProvider(data);
            if (!normalizedProvider) return;

            const coins = Number(data.coins) || 0;
            if (coins <= 0) return;

            const offerId = String(data.offerId || '').trim();

            let label = normalizedProvider;
            if (
                normalizedProvider !== 'Super Offer' &&
                normalizedProvider !== 'Daily Task' &&
                !/\(api integration\)$/i.test(normalizedProvider) &&
                normalizedProvider !== 'API Integration' &&
                offerId &&
                offerId !== 'null' &&
                offerId !== normalizedProvider
            ) {
                label = `${normalizedProvider} (${offerId})`;
            }

            if (!breakdownMap[label]) {
                breakdownMap[label] = {
                    name: label,
                    provider: normalizedProvider,
                    coins: 0,
                    count: 0
                };
            }
            breakdownMap[label].coins += coins;
            breakdownMap[label].count += 1;
            totalRangeCoins += coins;
            totalTasksCount += 1;
        });

        const breakdown = Object.values(breakdownMap)
            .map(item => ({
                ...item,
                coins: roundTaskCoins(item.coins)
            }))
            .sort((a, b) => b.coins - a.coins);

        const conversionRate = await getAppConversionRate();

        return res.json({
            success: true,
            conversionRate,
            range,
            isLifetimeFallback,
            totalCoins: roundTaskCoins(totalRangeCoins),
            totalTasks: totalTasksCount,
            user: {
                userId: userData.userId || userId,
                name: userData.displayName || userData.name || ('User ' + String(userId).slice(-4)),
                email: userData.email || '',
                photoUrl: userData.photoUrl || '',
                lifetimeCoins: roundTaskCoins(userData.totalCoins || userData.coins || 0)
            },
            breakdown
        });
    } catch (err) {
        console.error('🔥 User breakdown fetch error:', err);
        return res.status(500).json({ success: false, message: 'Internal server error' });
    }
});

// 5. MY EARNING ROUTES
router.get('/my-earning', adminAuth, checkPermission('myEarnings', 'dashboard'), async (req, res) => {
    try {
        const { name, email } = req.admin;
        const firebaseServices = req.firebaseServices;

        res.render('my-earning', {
            name,
            email,
            photo: name.split(' ').map(part => part[0]).join('').toUpperCase(),
            firebaseServices,
            activePage: 'my-earning'
        });
    } catch (err) {
        console.error('🔥 My Earning Page error:', err);
        res.status(500).send('Error loading page');
    }
});

// Earnings Caching and Calculation Helpers
const earningSummaryCache = {};

function isBonusProvider(providerName) {
    const p = String(providerName || '').trim().toLowerCase();
    return p.includes('signup') ||
        p.includes('sign up') ||
        p.includes('admin bonus') ||
        p.includes('bonus by admin') ||
        p.includes('added by admin') ||
        p.includes('referral bonus') ||
        p.includes('referral commission') ||
        p.includes('referral') ||
        p.includes('referrer');
}

function getEarningMetrics(coins, modeVal, earningConfig = {}) {
    const adEcpm = Number(earningConfig.adEcpm !== undefined ? earningConfig.adEcpm : 1.00);
    const offerwallRate = Number(earningConfig.offerwallRate !== undefined ? earningConfig.offerwallRate : 5100);
    const readEarnRate = Number(earningConfig.readEarnRate !== undefined ? earningConfig.readEarnRate : 1.00);

    if (modeVal === 'ads') {
        return {
            earnings: adEcpm / 1000,
            impressions: 1
        };
    } else if (modeVal === 'offerwall') {
        return {
            earnings: offerwallRate > 0 ? (coins / offerwallRate) : 0,
            impressions: 1
        };
    } else if (modeVal === 'read_earn') {
        return {
            earnings: readEarnRate / 1000,
            impressions: 2
        };
    }
    return { earnings: 0, impressions: 0 };
}

async function getEarningRecords(db, mode, startBound, endBound) {
    await connectMongo();
    const query = {};
    if (startBound || endBound) {
        query.timestamp = {};
        if (startBound) query.timestamp.$gte = startBound;
        if (endBound) query.timestamp.$lte = endBound;
    }

    const records = await RewardHistory.find(query).select('coins timestamp provider rewardType').lean();
    return records.filter(data => {
        const provider = String(data.provider || '').trim().toLowerCase();
        if (isBonusProvider(provider)) return false;

        if (mode === 'ads') {
            const adsProviders = [
                'streaks', 'daily check-in', 'check-in', 'super offer', 'game gems', 'app install gems',
                'battle free join', 'battle arena free join', 'battle arena', 'watch & earn', 'watch video',
                'daily tasks', 'daily task', 'diamond catch'
            ];
            return adsProviders.some(p => provider.includes(p) || p.includes(provider));
        } else if (mode === 'offerwall') {
            if (provider.includes('read & earn') || provider.includes('read')) return false;
            const nonOfferwall = [
                'streaks', 'daily check-in', 'check-in', 'game gems', 'app install gems',
                'battle free join', 'battle arena free join', 'battle arena', 'watch & earn', 'watch video',
                'referral commission', 'referral', 'signup', 'sign up', 'admin bonus', 'admin'
            ];
            return !nonOfferwall.some(p => provider.includes(p) || p.includes(provider));
        } else if (mode === 'read_earn') {
            return provider.includes('read & earn') || provider.includes('read');
        }
        return true;
    });
}

async function getSummaryEarningForRange(db, app, mode, startBound, endBound, todayStart, todayEnd, todayData = null, earningConfig = {}) {
    const tz = 'Asia/Kolkata';
    const nowIST = DateTime.now().setZone(tz);
    const startDT = DateTime.fromJSDate(startBound).setZone(tz);
    const endDT = DateTime.fromJSDate(endBound).setZone(tz);
    const todayStr = nowIST.toFormat('yyyy-MM-dd');

    let totalEarnings = 0;
    let totalImpressions = 0;

    let current = startDT;
    const dateRequests = [];
    let todayIncluded = false;

    while (current <= endDT) {
        if (current.startOf('day') > nowIST.startOf('day')) {
            current = current.plus({ days: 1 });
            continue;
        }
        const dateStr = current.toFormat('yyyy-MM-dd');

        if (dateStr === todayStr) {
            todayIncluded = true;
        } else {
            dateRequests.push({
                dateStr,
                startBound: current.startOf('day').toJSDate(),
                endBound: current.endOf('day').toJSDate()
            });
        }
        current = current.plus({ days: 1 });
    }

    if (todayIncluded) {
        if (todayData) {
            totalEarnings += todayData.earnings;
            totalImpressions += todayData.impressions;
        } else {
            const records = await getEarningRecords(db, mode, todayStart, todayEnd);
            records.forEach(rec => {
                const { earnings, impressions } = getEarningMetrics(Number(rec.coins) || 0, mode, earningConfig);
                totalEarnings += earnings;
                totalImpressions += impressions;
            });
        }
    }

    if (dateRequests.length > 0) {
        const dateStrings = dateRequests.map(r => r.dateStr);
        // Find existing in MongoDB
        const existing = await DailyEarningSummary.find({
            appName: app,
            mode,
            dateStr: { $in: dateStrings }
        });

        const existingMap = {};
        existing.forEach(e => {
            if (isBonusProvider(e.provider)) return;
            if (!existingMap[e.dateStr]) {
                existingMap[e.dateStr] = [];
            }
            existingMap[e.dateStr].push(e);
        });

        // Query missing days in parallel to save time
        const missingRequests = dateRequests.filter(req => !existingMap[req.dateStr]);

        if (missingRequests.length > 0) {
            const missingPromises = missingRequests.map(async (req) => {
                const records = await getEarningRecords(db, mode, req.startBound, req.endBound);
                const providerMap = {};

                if (records.length === 0) {
                    const saved = await DailyEarningSummary.findOneAndUpdate(
                        { appName: app, mode, provider: 'None', dateStr: req.dateStr },
                        { earnings: 0, impressions: 0 },
                        { upsert: true, new: true }
                    );
                    return { dateStr: req.dateStr, summaries: [saved] };
                }

                records.forEach(rec => {
                    const provider = String(rec.provider || 'Unknown').trim();
                    if (isBonusProvider(provider)) return;
                    const metrics = getEarningMetrics(Number(rec.coins) || 0, mode, earningConfig);
                    if (!providerMap[provider]) {
                        providerMap[provider] = { earnings: 0, impressions: 0 };
                    }
                    providerMap[provider].earnings += metrics.earnings;
                    providerMap[provider].impressions += metrics.impressions;
                });

                const savePromises = Object.entries(providerMap).map(async ([provider, data]) => {
                    return await DailyEarningSummary.findOneAndUpdate(
                        { appName: app, mode, provider, dateStr: req.dateStr },
                        { earnings: data.earnings, impressions: data.impressions },
                        { upsert: true, new: true }
                    );
                });

                const savedSummaries = await Promise.all(savePromises);
                return { dateStr: req.dateStr, summaries: savedSummaries };
            });

            const results = await Promise.all(missingPromises);
            results.forEach(res => {
                existingMap[res.dateStr] = res.summaries;
            });
        }

        // Aggregate all values from existingMap
        dateRequests.forEach(req => {
            const daySummaries = existingMap[req.dateStr] || [];
            daySummaries.forEach(daySummary => {
                if (isBonusProvider(daySummary.provider)) return;
                totalEarnings += daySummary.earnings;
                totalImpressions += daySummary.impressions;
            });
        });
    }

    return { earnings: totalEarnings, impressions: totalImpressions };
}

router.get('/api/my-earning/stats', adminAuth, checkPermission('myEarnings', 'dashboard'), async (req, res) => {
    try {
        const app = String(req.query?.app || '').trim();
        const mode = String(req.query?.mode || 'ads').trim();
        const range = String(req.query?.range || 'today').trim();
        const startDate = String(req.query?.startDate || '').trim();
        const endDate = String(req.query?.endDate || '').trim();

        if (!app) {
            return res.status(400).json({ success: false, message: 'app param required' });
        }
        if (!['ads', 'offerwall', 'read_earn'].includes(mode)) {
            return res.status(400).json({ success: false, message: 'invalid mode parameter' });
        }

        await connectMongo();
        const firebaseServices = req.firebaseServices || [];
        const targetService = pickFirebaseService(firebaseServices, app) || firebaseServices[0];
        const db = targetService?.db;
        if (!db) {
            return res.status(400).json({ success: false, message: `Firebase database not initialized for app: ${app}` });
        }

        let earningConfig = { adEcpm: 0.5 };
        try {
            const appDataDoc = await AppData.findOne({ appName: app }).lean();
            if (appDataDoc) {
                earningConfig = appDataDoc.earningConfig || earningConfig;
            }
        } catch (e) {
            // Ignore error
        }

        const tz = 'Asia/Kolkata';
        const nowIST = DateTime.now().setZone(tz);

        // Summary Date Bounds (Today, Yesterday, This Month, Last Month)
        const todayStart = nowIST.startOf('day').toJSDate();
        const todayEnd = nowIST.endOf('day').toJSDate();

        const yesterdayStart = nowIST.minus({ days: 1 }).startOf('day').toJSDate();
        const yesterdayEnd = nowIST.minus({ days: 1 }).endOf('day').toJSDate();

        const thisMonthStart = nowIST.startOf('month').toJSDate();
        const thisMonthEnd = nowIST.endOf('month').toJSDate();

        const lastMonthStart = nowIST.minus({ months: 1 }).startOf('month').toJSDate();
        const lastMonthEnd = nowIST.minus({ months: 1 }).endOf('month').toJSDate();

        // Selected Range Bounds
        let start = null, end = null;
        if (range === 'today') {
            start = todayStart;
            end = todayEnd;
        } else if (range === 'yesterday') {
            start = yesterdayStart;
            end = yesterdayEnd;
        } else if (range === 'last7') {
            start = nowIST.minus({ days: 6 }).startOf('day').toJSDate();
            end = todayEnd;
        } else if (range === 'last30') {
            start = nowIST.minus({ days: 29 }).startOf('day').toJSDate();
            end = todayEnd;
        } else if (range === 'this_month') {
            start = thisMonthStart;
            end = thisMonthEnd;
        } else if (range === 'last_month') {
            start = lastMonthStart;
            end = lastMonthEnd;
        } else if (range === 'custom') {
            if (startDate) {
                start = DateTime.fromISO(startDate, { zone: tz }).startOf('day').toJSDate();
            }
            if (endDate) {
                end = DateTime.fromISO(endDate, { zone: tz }).endOf('day').toJSDate();
            }
        }

        // 1. Fetch Today's Firestore records once to avoid multiple parallel scans
        const todayRecords = await getEarningRecords(db, mode, todayStart, todayEnd);
        let todayValEarnings = 0;
        let todayValImpressions = 0;
        todayRecords.forEach(rec => {
            const { earnings, impressions } = getEarningMetrics(Number(rec.coins) || 0, mode, earningConfig);
            todayValEarnings += earnings;
            todayValImpressions += impressions;
        });

        const todayData = { earnings: todayValEarnings, impressions: todayValImpressions };

        // Calculate Summary Cards concurrently (uses Mongo hybrid aggregation)
        const [
            todaySummary,
            yesterdaySummary,
            thisMonthSummary,
            lastMonthSummary
        ] = await Promise.all([
            getSummaryEarningForRange(db, app, mode, todayStart, todayEnd, todayStart, todayEnd, todayData, earningConfig),
            getSummaryEarningForRange(db, app, mode, yesterdayStart, yesterdayEnd, todayStart, todayEnd, todayData, earningConfig),
            getSummaryEarningForRange(db, app, mode, thisMonthStart, thisMonthEnd, todayStart, todayEnd, todayData, earningConfig),
            getSummaryEarningForRange(db, app, mode, lastMonthStart, lastMonthEnd, todayStart, todayEnd, todayData, earningConfig)
        ]);

        const todayEarnings = todaySummary.earnings;
        const yesterdayEarnings = yesterdaySummary.earnings;
        const thisMonthEarnings = thisMonthSummary.earnings;
        const lastMonthEarnings = lastMonthSummary.earnings;

        // Calculate Selected Range Metrics, breakdown, and graph data dynamically using Mongo daily summaries
        let totalEarnings = 0;
        let totalImpressions = 0;
        const providerMap = {};
        const summaryByDate = {}; // dateStr -> earnings

        // Helper: dynamic graph buckets
        function getGraphBuckets(startBound, endBound) {
            if (!startBound || !endBound) return [];
            const dayMs = 24 * 60 * 60 * 1000;
            const totalDays = Math.floor((endBound.getTime() - startBound.getTime()) / dayMs) + 1;

            if (totalDays > 90) {
                const list = [];
                const startDT = DateTime.fromJSDate(startBound).setZone(tz);
                const endDT = DateTime.fromJSDate(endBound).setZone(tz);
                let current = startDT.startOf('month');
                while (current <= endDT) {
                    list.push({
                        start: current.toJSDate(),
                        end: current.endOf('month').toJSDate(),
                        label: current.toFormat('MMM yyyy'),
                        dateStrings: []
                    });
                    current = current.plus({ months: 1 });
                }
                return list;
            } else {
                const list = [];
                for (let i = 0; i < totalDays; i++) {
                    const dayStart = new Date(startBound.getTime() + (i * dayMs));
                    dayStart.setHours(0, 0, 0, 0);
                    const dayEnd = new Date(dayStart);
                    dayEnd.setHours(23, 59, 59, 999);
                    list.push({
                        start: dayStart,
                        end: dayEnd,
                        label: dayStart.toLocaleDateString('en-IN', { day: '2-digit', month: 'short' }),
                        dateStrings: [DateTime.fromJSDate(dayStart).setZone(tz).toFormat('yyyy-MM-dd')]
                    });
                }
                return list;
            }
        }

        // Build Graph buckets
        let graphBuckets = [];
        if (range === 'lifetime') {
            const graphStart = nowIST.minus({ days: 29 }).startOf('day').toJSDate();
            graphBuckets = getGraphBuckets(graphStart, todayEnd);
        } else if (start && end) {
            graphBuckets = getGraphBuckets(start, end);
        }

        // Gather dates belonging to past range and check if Today is in the selected range
        const pastDateStrings = [];
        const todayStr = nowIST.toFormat('yyyy-MM-dd');
        let todayIncluded = false;

        graphBuckets.forEach(b => {
            if (b.dateStrings.length === 0) {
                let curr = DateTime.fromJSDate(b.start).setZone(tz);
                const endCurr = DateTime.fromJSDate(b.end).setZone(tz);
                while (curr <= endCurr) {
                    b.dateStrings.push(curr.toFormat('yyyy-MM-dd'));
                    curr = curr.plus({ days: 1 });
                }
            }

            b.dateStrings.forEach(dStr => {
                if (dStr === todayStr) {
                    todayIncluded = true;
                } else {
                    pastDateStrings.push(dStr);
                }
            });
        });

        // Ensure any missing days in the selected range are aggregated and saved to MongoDB
        const ensureStart = range === 'lifetime' ? nowIST.minus({ days: 29 }).startOf('day').toJSDate() : start;
        const ensureEnd = range === 'lifetime' ? todayEnd : end;
        if (ensureStart && ensureEnd) {
            await getSummaryEarningForRange(db, app, mode, ensureStart, ensureEnd, todayStart, todayEnd, todayData, earningConfig);
        }

        // 1. Fetch pre-aggregated summaries from MongoDB for past days
        const summaries = pastDateStrings.length > 0 ? await DailyEarningSummary.find({
            appName: app,
            mode,
            dateStr: { $in: pastDateStrings }
        }) : [];

        summaries.forEach(s => {
            if (isBonusProvider(s.provider)) return;
            if (!summaryByDate[s.dateStr]) {
                summaryByDate[s.dateStr] = 0;
            }
            summaryByDate[s.dateStr] += s.earnings;

            const provider = s.provider;
            if (!providerMap[provider]) {
                providerMap[provider] = { earnings: 0, count: 0 };
            }
            providerMap[provider].earnings += s.earnings;
            providerMap[provider].count += s.impressions;
            totalEarnings += s.earnings;
            totalImpressions += s.impressions;
        });

        // 2. Reuse Today's data from Firestore if included in selected range
        if (todayIncluded) {
            let todaySumEarnings = 0;
            todayRecords.forEach(rec => {
                if (isBonusProvider(rec.provider)) return;
                const { earnings, impressions } = getEarningMetrics(Number(rec.coins) || 0, mode, earningConfig);
                const provider = String(rec.provider || 'Unknown').trim();

                if (!providerMap[provider]) {
                    providerMap[provider] = { earnings: 0, count: 0 };
                }
                providerMap[provider].earnings += earnings;
                providerMap[provider].count += impressions;

                todaySumEarnings += earnings;
                totalEarnings += earnings;
                totalImpressions += impressions;
            });
            summaryByDate[todayStr] = todaySumEarnings;
        }

        // Build Graph Data
        const graphData = graphBuckets.map(b => {
            let bucketEarnings = 0;
            b.dateStrings.forEach(dStr => {
                bucketEarnings += (summaryByDate[dStr] || 0);
            });
            return {
                label: b.label,
                earnings: Number(bucketEarnings.toFixed(4))
            };
        });

        const breakdown = Object.entries(providerMap).map(([name, data]) => ({
            name,
            earnings: Number(data.earnings.toFixed(4)),
            count: data.count
        })).sort((a, b) => b.earnings - a.earnings);

        return res.json({
            success: true,
            summary: {
                today: Number(todayEarnings.toFixed(4)),
                yesterday: Number(yesterdayEarnings.toFixed(4)),
                thisMonth: Number(thisMonthEarnings.toFixed(4)),
                lastMonth: Number(lastMonthEarnings.toFixed(4))
            },
            selected: {
                totalEarnings: Number(totalEarnings.toFixed(4)),
                totalImpressions
            },
            breakdown,
            graphData
        });

    } catch (err) {
        console.error('🔥 My Earning Stats error:', err);
        return res.status(500).json({ success: false, message: 'Internal server error' });
    }
});

router.get('/api/my-earning/provider-users', adminAuth, checkPermission('myEarnings', 'dashboard'), async (req, res) => {
    try {
        const app = String(req.query?.app || '').trim();
        const mode = String(req.query?.mode || 'ads').trim();
        const range = String(req.query?.range || 'today').trim();
        const startDate = String(req.query?.startDate || '').trim();
        const endDate = String(req.query?.endDate || '').trim();
        const providerName = String(req.query?.provider || '').trim();

        if (!app) {
            return res.status(400).json({ success: false, message: 'app param required' });
        }
        if (!providerName) {
            return res.status(400).json({ success: false, message: 'provider param required' });
        }
        if (!['ads', 'offerwall', 'read_earn'].includes(mode)) {
            return res.status(400).json({ success: false, message: 'invalid mode parameter' });
        }

        await connectMongo();
        const appDataDoc = await AppData.findOne({ appName: app }).lean();
        const earningConfig = appDataDoc?.earningConfig || {};

        const tz = 'Asia/Kolkata';
        const nowIST = DateTime.now().setZone(tz);

        // Selected Range Bounds
        let start = null, end = null;
        if (range === 'today') {
            start = nowIST.startOf('day').toJSDate();
            end = nowIST.endOf('day').toJSDate();
        } else if (range === 'yesterday') {
            start = nowIST.minus({ days: 1 }).startOf('day').toJSDate();
            end = nowIST.minus({ days: 1 }).endOf('day').toJSDate();
        } else if (range === 'last7') {
            start = nowIST.minus({ days: 6 }).startOf('day').toJSDate();
            end = nowIST.endOf('day').toJSDate();
        } else if (range === 'last30') {
            start = nowIST.minus({ days: 29 }).startOf('day').toJSDate();
            end = nowIST.endOf('day').toJSDate();
        } else if (range === 'this_month') {
            start = nowIST.startOf('month').toJSDate();
            end = nowIST.endOf('month').toJSDate();
        } else if (range === 'last_month') {
            start = nowIST.minus({ months: 1 }).startOf('month').toJSDate();
            end = nowIST.minus({ months: 1 }).endOf('month').toJSDate();
        } else if (range === 'custom') {
            if (startDate) {
                start = DateTime.fromISO(startDate, { zone: tz }).startOf('day').toJSDate();
            }
            if (endDate) {
                end = DateTime.fromISO(endDate, { zone: tz }).endOf('day').toJSDate();
            }
        }

        // Query MongoDB RewardHistory
        const mongoQuery = {
            $or: [
                { appName: app },
                { appName: { $regex: new RegExp(`^${app.replace(/[.*+?^${}()|[\\]\\\\]/g, '\\\\$&')}$`, 'i') } }
            ]
        };
        if (start || end) {
            mongoQuery.timestamp = {};
            if (start) mongoQuery.timestamp.$gte = start;
            if (end) mongoQuery.timestamp.$lte = end;
        }

        const rewardsList = await RewardHistory.find(mongoQuery).lean();

        const records = rewardsList.filter(rec => {
            const provider = String(rec.provider || '').trim();
            if (!provider || isBonusProvider(provider)) return false;

            if (providerName) {
                const p1 = provider.toLowerCase();
                const p2 = providerName.toLowerCase();
                if (p1 !== p2 && !p1.includes(p2) && !p2.includes(p1)) return false;
            }

            if (mode === 'ads') {
                const adsProviders = [
                    'streaks', 'daily check-in', 'check-in', 'super offer', 'game gems', 'app install gems',
                    'battle free join', 'battle arena free join', 'battle arena', 'watch & earn', 'watch video',
                    'daily tasks', 'daily task', 'arrow wave', 'diamond catch'
                ];
                if (!adsProviders.some(p => provider.toLowerCase().includes(p) || p.includes(provider.toLowerCase()))) return false;
            } else if (mode === 'offerwall') {
                if (provider.toLowerCase().includes('read & earn') || provider.toLowerCase().includes('read')) return false;
                const nonOfferwall = [
                    'streaks', 'daily check-in', 'check-in', 'game gems', 'app install gems',
                    'battle free join', 'battle arena free join', 'battle arena', 'watch & earn', 'watch video',
                    'referral commission', 'referral'
                ];
                if (nonOfferwall.some(p => provider.toLowerCase().includes(p) || p.includes(provider.toLowerCase()))) return false;
            } else if (mode === 'read_earn') {
                if (!provider.toLowerCase().includes('read')) return false;
            }
            return true;
        });

        // Aggregate by userId
        const userMap = {};
        records.forEach(rec => {
            const userId = rec.userId;
            if (!userId) return;

            const { earnings, impressions } = getEarningMetrics(Number(rec.coins) || 0, mode, earningConfig);
            if (!userMap[userId]) {
                userMap[userId] = {
                    userId,
                    earnings: 0,
                    count: 0,
                    coins: 0
                };
            }
            userMap[userId].earnings += earnings;
            userMap[userId].count += impressions;
            userMap[userId].coins += Number(rec.coins) || 0;
        });

        // Sort and limit
        const sortedUsers = Object.values(userMap)
            .sort((a, b) => b.earnings - a.earnings)
            .slice(0, 150);

        // Fetch User profile details (email, name) from MongoDB
        const userIds = sortedUsers.map(u => u.userId);
        const dbUsers = await User.find({
            $or: [
                { userId: { $in: userIds } },
                { uid: { $in: userIds } }
            ]
        }).lean();

        const userDetailsMap = {};
        dbUsers.forEach(uDoc => {
            const key = uDoc.userId || uDoc.uid;
            if (key) {
                userDetailsMap[key] = {
                    name: uDoc.displayName || uDoc.name || 'Unknown User',
                    email: uDoc.email || 'N/A'
                };
            }
        });

        const result = sortedUsers.map(u => ({
            ...u,
            earnings: Number(u.earnings.toFixed(4)),
            name: userDetailsMap[u.userId]?.name || 'Unknown User',
            email: userDetailsMap[u.userId]?.email || 'N/A'
        }));

        return res.json({
            success: true,
            provider: providerName,
            users: result
        });

    } catch (err) {
        console.error('🔥 Fetch provider users error:', err);
        return res.status(500).json({ success: false, message: 'Internal server error' });
    }
});

// ============================================
// PROMOTION MANAGER
// ============================================
router.get('/manage-promotions', adminAuth, checkPermission('promotions'), async (req, res) => {
    try {
        const { name, email } = req.admin;
        const firebaseServices = req.firebaseServices;
        const promotions = await PromotionRequest.find({}).sort({ createdAt: -1 });

        res.render('promotions/manage', {
            name,
            email,
            photo: name.split(' ').map(part => part[0]).join('').toUpperCase(),
            firebaseServices,
            promotions,
            activePage: 'promotions',
            admin: req.admin
        });
    } catch (err) {
        console.error('❌ Manage promotions page error:', err);
        res.status(500).send('Error loading promotions');
    }
});

router.post('/update-promotion-status', adminAuth, checkPermission('promotions'), async (req, res) => {
    try {
        const { id, status, adminReply } = req.body;
        if (!id || !status) {
            return res.status(400).json({ success: false, message: 'ID and Status are required' });
        }

        const promo = await PromotionRequest.findById(id);
        if (!promo) {
            return res.status(404).json({ success: false, message: 'Promotion request not found' });
        }

        promo.status = status;
        if (adminReply !== undefined) {
            promo.adminReply = adminReply;
        }

        await promo.save();

        // Send push notification to the user
        try {
            await sendNotificationViaApi({
                title: 'Promotion Request Update',
                body: `Your promotion request status has been updated to "${status.toUpperCase()}".${adminReply ? '\nReply: ' + adminReply : ''}`,
                userId: promo.userId,
                type: 'service',
            });
        } catch (notifErr) {
            console.error('🔥 Failed to send promotion request status update notification:', notifErr.message);
        }

        return res.json({ success: true, message: 'Promotion status updated successfully', data: promo });
    } catch (err) {
        console.error('🔥 Update promotion status error:', err);
        return res.status(500).json({ success: false, message: 'Internal server error' });
    }
});

// ============================================
// SUPPORT MANAGER
// ============================================
router.get('/manage-support', adminAuth, checkPermission('support'), async (req, res) => {
    try {
        await connectMongo();
        const { name, email } = req.admin;
        const firebaseServices = req.firebaseServices;
        const tickets = await SupportRequest.find({}).sort({ createdAt: -1 });

        res.render('support/manage', {
            name,
            email,
            photo: name.split(' ').map(part => part[0]).join('').toUpperCase(),
            firebaseServices,
            tickets,
            activePage: 'support',
            admin: req.admin
        });
    } catch (err) {
        console.error('❌ Manage support page error:', err);
        res.status(500).send('Error loading support tickets');
    }
});

router.post('/reply-support-ticket', adminAuth, checkPermission('support'), async (req, res) => {
    try {
        await connectMongo();
        const { id, status, adminReply } = req.body;
        if (!id || !status) {
            return res.status(400).json({ success: false, message: 'ID and Status are required' });
        }

        const ticket = await SupportRequest.findById(id);
        if (!ticket) {
            return res.status(404).json({ success: false, message: 'Support ticket not found' });
        }

        ticket.status = status;
        if (adminReply !== undefined) {
            ticket.adminReply = adminReply;
        }

        await ticket.save();

        // Send push notification to the user
        try {
            await sendNotificationViaApi({
                title: 'Support Ticket Update',
                body: `Your support ticket status has been updated to "${status.replace('_', ' ').toUpperCase()}".${adminReply ? '\nReply: ' + adminReply : ''}`,
                userId: ticket.userId,
                type: 'support',
            });
        } catch (notifErr) {
            console.error('🔥 Failed to send support ticket update notification:', notifErr.message);
        }

        return res.json({ success: true, message: 'Support ticket updated successfully', data: ticket });
    } catch (err) {
        console.error('🔥 Reply support ticket error:', err);
        return res.status(500).json({ success: false, message: 'Internal server error' });
    }
});

router.post('/delete-support-ticket', adminAuth, checkPermission('support'), async (req, res) => {
    try {
        await connectMongo();
        const { id } = req.body;
        if (!id) {
            return res.status(400).json({ success: false, message: 'ID is required' });
        }

        const ticket = await SupportRequest.findByIdAndDelete(id);
        if (!ticket) {
            return res.status(404).json({ success: false, message: 'Support ticket not found' });
        }

        return res.json({ success: true, message: 'Support ticket deleted successfully' });
    } catch (err) {
        console.error('🔥 Delete support ticket error:', err);
        return res.status(500).json({ success: false, message: 'Internal server error' });
    }
});

router.post('/delete-promotion-request', adminAuth, checkPermission('promotions'), async (req, res) => {
    try {
        const { id } = req.body;
        if (!id) {
            return res.status(400).json({ success: false, message: 'ID is required' });
        }

        const promo = await PromotionRequest.findByIdAndDelete(id);
        if (!promo) {
            return res.status(404).json({ success: false, message: 'Promotion request not found' });
        }

        return res.json({ success: true, message: 'Promotion request deleted successfully' });
    } catch (err) {
        console.error('🔥 Delete promotion request error:', err);
        return res.status(500).json({ success: false, message: 'Internal server error' });
    }
});

// ==================== ACCOUNT DELETION REQUEST ROUTES ====================

// Page: Manage Account Deletion Requests
router.get('/manage-deletions', adminAuth, checkPermission('users'), async (req, res) => {
    try {
        await connectMongo();

        const firebaseServices = req.firebaseServices || [];
        const admin = req.admin || { role: 'admin', permissions: {} };
        const name = admin.name || 'Admin';
        const photo = name.split(' ').map(part => part[0]).join('').toUpperCase() || 'A';

        res.render('deletions/manage', {
            admin,
            activePage: 'deletions',
            title: 'Account Deletions',
            photo,
            firebaseServices,
        });
    } catch (err) {
        console.error('❌ Manage deletions page error:', err);
        res.status(500).send('Error loading account deletions page');
    }
});

// API: Get List of Deletion Requests
router.get('/api/admin/delete-requests', adminAuth, checkPermission('users'), async (req, res) => {
    try {
        await connectMongo();
        const requests = await User.find({ delete_requested: true })
            .select('userId email displayName photoUrl delete_requested_at coins gems deviceId')
            .sort({ delete_requested_at: -1 })
            .lean();

        return res.json({ success: true, requests });
    } catch (err) {
        console.error('🔥 Fetch delete requests error:', err);
        return res.status(500).json({ success: false, message: 'Internal server error' });
    }
});

// API: Approve Deletion Request
router.post('/api/admin/delete-request/approve', adminAuth, checkPermission('users'), async (req, res) => {
    try {
        await connectMongo();
        const { userId } = req.body;
        if (!userId) {
            return res.status(400).json({ success: false, message: 'userId is required' });
        }

        const user = await User.findOneAndUpdate(
            { userId },
            {
                $set: {
                    account_deleted: true,
                    account_deleted_at: new Date(),
                    isBlocked: false,
                    blocked: false,
                    delete_requested: false,
                    delete_requested_at: null
                }
            },
            { new: true }
        );

        if (!user) {
            return res.status(404).json({ success: false, message: 'User not found' });
        }

        // Invalidate cache immediately so new state is reflected
        try {
            if (cacheService && cacheService.del) {
                await cacheService.del('user_data_' + userId);
                await cacheService.del('so_user_' + userId);
                if (user.email) {
                    await cacheService.del('user_data_' + user.email);
                    await cacheService.del('so_user_' + user.email);
                }
            }
        } catch (_) { }

        return res.json({ success: true, message: 'Account deletion approved. User marked as deleted (not blocked).' });
    } catch (err) {
        console.error('🔥 Approve delete request error:', err);
        return res.status(500).json({ success: false, message: 'Internal server error' });
    }
});

// API: Reject Deletion Request
router.post('/api/admin/delete-request/reject', adminAuth, checkPermission('users'), async (req, res) => {
    try {
        await connectMongo();
        const { userId } = req.body;
        if (!userId) {
            return res.status(400).json({ success: false, message: 'userId is required' });
        }

        const user = await User.findOneAndUpdate(
            { userId },
            {
                $set: {
                    delete_requested: false,
                    delete_requested_at: null
                }
            },
            { new: true }
        );

        if (!user) {
            return res.status(404).json({ success: false, message: 'User not found' });
        }

        return res.json({ success: true, message: 'Account deletion request rejected/cancelled successfully' });
    } catch (err) {
        console.error('🔥 Reject delete request error:', err);
        return res.status(500).json({ success: false, message: 'Internal server error' });
    }
});

// API: Full Wipe Deletion Request (A-to-Z Wipe from Database & Firebase)
router.post('/api/admin/delete-request/wipe', adminAuth, checkPermission('users'), async (req, res) => {
    try {
        const body = req.body || {};
        const userId = String(body.userId || '').trim();
        const email = String(body.email || '').trim();
        const selectedApp = String(body.selectedApp || body.appName || '').trim();

        if (!userId) {
            return res.status(400).json({ success: false, message: 'userId is required for wiping data' });
        }

        const wipeRes = await executeUserFullWipe({ userId, email, selectedApp });

        return res.json({
            success: true,
            message: `User (${userId}) and ALL associated data (A to Z) permanently wiped successfully!${wipeRes.firebaseDeleted ? ' Firebase Auth deleted.' : ''}`
        });
    } catch (err) {
        console.error('🔥 Full wipe delete request error:', err);
        return res.status(500).json({
            success: false,
            message: `Error wiping user data: ${err.message || 'Server error'}`
        });
    }
});

// API: Get List of Deleted Accounts History (account_deleted: true)
router.get('/api/admin/deleted-history', adminAuth, checkPermission('users'), async (req, res) => {
    try {
        await connectMongo();
        const limit = Math.min(parseInt(req.query.limit) || 200, 1000);
        const history = await User.find({ account_deleted: true })
            .select('userId email displayName photoUrl account_deleted_at updatedAt createdAt coins gems deviceId isBlocked')
            .sort({ account_deleted_at: -1, updatedAt: -1 })
            .limit(limit)
            .lean();

        return res.json({ success: true, history });
    } catch (err) {
        console.error('🔥 Fetch deleted history error:', err);
        return res.status(500).json({ success: false, message: 'Internal server error' });
    }
});

// API: Restore Deleted User Account (sets account_deleted: false)
router.post('/api/admin/delete-request/restore', adminAuth, checkPermission('users'), async (req, res) => {
    try {
        await connectMongo();
        const { userId } = req.body;
        if (!userId) {
            return res.status(400).json({ success: false, message: 'userId is required' });
        }

        const user = await User.findOneAndUpdate(
            { userId },
            {
                $set: {
                    account_deleted: false,
                    account_deleted_at: null,
                    delete_requested: false,
                    delete_requested_at: null,
                    isBlocked: false,
                    blocked: false
                }
            },
            { new: true }
        );

        if (!user) {
            return res.status(404).json({ success: false, message: 'User not found' });
        }

        // Invalidate cache immediately so user can login normally
        try {
            if (cacheService && cacheService.del) {
                await cacheService.del('user_data_' + userId);
                await cacheService.del('so_user_' + userId);
                if (user.email) {
                    await cacheService.del('user_data_' + user.email);
                    await cacheService.del('so_user_' + user.email);
                }
            }
        } catch (_) { }

        return res.json({ success: true, message: 'User account restored successfully! User can now sign in normally.' });
    } catch (err) {
        console.error('🔥 Restore user error:', err);
        return res.status(500).json({ success: false, message: 'Internal server error' });
    }
});

// ==================== BATTLE ARENA SUB-SIDEBAR ADMIN ROUTES ====================
const battleAdminRoutes = require('../battle-arena/routes/battleAdminRoutes');
router.use('/admin/battle-arena', adminAuth, checkPermission('battleArena'), battleAdminRoutes);

// ==================== DAILY CHALLENGE ADMIN ROUTES ====================
const dailyChallengeAdminRoutes = require('./modules/dailyChallengeAdminRoutes');
router.use(dailyChallengeAdminRoutes);

// ==================== APP TRACKING & GA4 ANALYTICS ADMIN ROUTES ====================
const appTrackingRoutes = require('./modules/appTrackingRoutes');
router.use(appTrackingRoutes);

// ==================== CAMPAIGN USERS (TrackMyUser & Google Ads) ADMIN ROUTES ====================
const campaignUsersRoutes = require('./modules/campaignUsersRoutes');
router.use(campaignUsersRoutes);

module.exports = router;
