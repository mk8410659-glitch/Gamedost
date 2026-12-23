const express = require('express');
const router = express.Router();
const connectMongo = require('../../admin/middlewares/connectMongo');
const AppData = require('../../admin/models/appData');
const OffersSettings = require('../../admin/models/offersSettings');
const ReferralSettings = require('../../admin/models/referralSettings');
const cryptoMiddleware = require('../../admin/middlewares/cryptoMiddleware');
const cacheService = require('../../services/cacheService');
const { resolveOfferwallEnvFallbacks } = require('../../services/offerwallEnvService');
const BannerClickLogs = require('../../admin/models/bannerClickLogs');

function getClientIp(req) {
    const cfIp = req.headers['cf-connecting-ip'];
    if (cfIp) return cfIp.trim();
    const forwarded = req.headers['x-forwarded-for'];
    if (forwarded) return forwarded.split(',')[0].trim();
    const realIp = req.headers['x-real-ip'];
    if (realIp) return realIp.trim();
    return req.ip || req.socket?.remoteAddress || '';
}

// Get App Configurations API
router.post(['/app-data', '/get-app-data'], cryptoMiddleware, async (req, res) => {
    try {
        if (!req.rawPayload) {
            return res.status(400).json({ success: false, message: 'Encryption required' });
        }

        const cacheKey = 'global:appData';
        const cachedData = await cacheService.get(cacheKey);
        if (cachedData) {
            return res.json({
                success: true,
                ...cachedData
            });
        }

        await connectMongo();
        const { getOrCreateConfig } = require('./trackMyUserRoutes');
        const [appDataDoc, offersDoc, referralDoc, tmuDoc] = await Promise.all([
            AppData.findOne({ key: 'appData' }).lean(),
            OffersSettings.findOne({ key: 'offersSettings' }).lean(),
            ReferralSettings.findOne({ key: 'referralSettings' }).lean(),
            getOrCreateConfig()
        ]);

        const rawOffersSettings = offersDoc?.config || {};
        const resolvedOffersSettings = resolveOfferwallEnvFallbacks(rawOffersSettings);

        const resolvedOneSignalAppId = String(
            appDataDoc?.config?.oneSignalAppId ||
            appDataDoc?.oneSignalAppId ||
            process.env.ONESIGNAL_APP_ID ||
            ''
        ).trim();

        const rawDevSkipUsers = Array.isArray(appDataDoc?.config?.devCheckSkipUsers)
            ? appDataDoc.config.devCheckSkipUsers.map(x => String(x || '').trim()).filter(Boolean)
            : [];
        let devCheckSkipList = rawDevSkipUsers.map(x => x.toLowerCase());
        if (rawDevSkipUsers.length > 0) {
            try {
                const User = require('../../admin/models/user');
                const mongoose = require('mongoose');
                const escapedRegexes = rawDevSkipUsers.map(x => new RegExp(`^${x.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}$`, 'i'));
                const validObjIds = rawDevSkipUsers.filter(x => mongoose.Types.ObjectId.isValid(x));
                const orConditions = [
                    { email: { $in: escapedRegexes } },
                    { userId: { $in: rawDevSkipUsers } },
                    { referralCode: { $in: escapedRegexes } },
                    { deviceId: { $in: rawDevSkipUsers } },
                    { physicalDeviceId: { $in: rawDevSkipUsers } },
                ];
                if (validObjIds.length > 0) {
                    orConditions.push({ _id: { $in: validObjIds } });
                }
                const matchedUsers = await User.find({ $or: orConditions })
                    .select('userId email referralCode deviceId physicalDeviceId gaid')
                    .lean();
                const tokenSet = new Set(devCheckSkipList);
                for (const u of matchedUsers) {
                    if (u._id) tokenSet.add(String(u._id).trim().toLowerCase());
                    if (u.userId) tokenSet.add(String(u.userId).trim().toLowerCase());
                    if (u.email) tokenSet.add(String(u.email).trim().toLowerCase());
                    if (u.referralCode) tokenSet.add(String(u.referralCode).trim().toLowerCase());
                    if (u.deviceId) tokenSet.add(String(u.deviceId).trim().toLowerCase());
                    if (u.physicalDeviceId) tokenSet.add(String(u.physicalDeviceId).trim().toLowerCase());
                    if (u.gaid) tokenSet.add(String(u.gaid).trim().toLowerCase());
                }
                devCheckSkipList = Array.from(tokenSet).filter(Boolean);
            } catch (skipErr) {
                console.error('⚠️ devCheckSkipUsers resolve warning:', skipErr.message);
            }
        }

        const appDataConfig = {
            ...(appDataDoc?.config || {}),
            devCheckSkipUsers: rawDevSkipUsers,
            devCheckSkipList,
            conversionRate: Number(appDataDoc?.config?.conversionRate || appDataDoc?.conversionRate || 150),
            showCoinConversionRate: Boolean(appDataDoc?.config?.showCoinConversionRate ?? appDataDoc?.showCoinConversionRate ?? false),
            screenBanners: appDataDoc?.config?.screenBanners || {},
            adsConfig: appDataDoc?.config?.adsConfig || appDataDoc?.config?.adsSettings || {},
            adsSettings: appDataDoc?.config?.adsSettings || appDataDoc?.config?.adsConfig || {},
            oneSignalAppId: resolvedOneSignalAppId,
            apiKey: process.env.API_KEY || ''
        };

        const responsePayload = {
            appData: appDataConfig,
            offersSettings: resolvedOffersSettings,
            referralSettings: referralDoc?.config || {},
            trackMyUser: {
                sdkKey: tmuDoc?.sdkKey || '',
                isEnabled: Boolean(tmuDoc?.isEnabled),
                events: (tmuDoc?.events || []).filter(e => e.isEnabled).map(e => ({
                    screenName: e.screenName,
                    actionName: e.actionName,
                    eventCode: e.eventCode || '',
                    isEnabled: true,
                    mode: e.mode || ((e.milestones && e.milestones.length > 0) ? 'milestones' : 'single'),
                    triggerCount: e.triggerCount || 1,
                    milestones: (e.milestones || []).map(m => ({ count: Number(m.count), eventCode: String(m.eventCode || '').trim() })),
                    triggerMilestones: (e.milestones && e.milestones.length > 0) ? e.milestones.map(m => m.count) : (e.triggerMilestones || [e.triggerCount || 1]),
                    triggerType: e.triggerType || 'every'
                }))
            }
        };

        // Cache using dynamic admin global TTL setting (default: 300s)
        await cacheService.set(cacheKey, responsePayload, cacheService.getTtl('global'));

        return res.json({
            success: true,
            ...responsePayload
        });
    } catch (err) {
        console.error('❌ Error fetching app data:', err);
        return res.status(500).json({ success: false, message: 'Failed to fetch app data' });
    }
});

// Track Screen Banner Click
router.post(['/banner/click', '/api/banner/click'], async (req, res) => {
    try {
        await connectMongo();
        const { screenKey, clickUrl, userId } = req.body || {};
        if (!screenKey) {
            return res.status(400).json({ success: false, message: 'screenKey is required' });
        }

        const now = new Date();
        const istOffset = 5.5 * 60 * 60 * 1000;
        const istTime = new Date(now.getTime() + istOffset);
        const dateStr = istTime.toISOString().slice(0, 10); // 'YYYY-MM-DD'
        const clientIp = getClientIp(req);

        await BannerClickLogs.create({
            screenKey: String(screenKey).trim(),
            userId: String(userId || '').trim(),
            clickUrl: String(clickUrl || '').trim(),
            date: dateStr,
            ipAddress: clientIp,
        });

        return res.json({ success: true });
    } catch (err) {
        console.error('❌ Error recording banner click:', err);
        return res.status(500).json({ success: false, message: 'Failed to record click' });
    }
});

module.exports = router;
