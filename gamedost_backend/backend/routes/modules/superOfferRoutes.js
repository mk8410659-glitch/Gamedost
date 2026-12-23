const express = require('express');
const router = express.Router();
const path = require('path');
const fs = require('fs');
const connectMongo = require('../../admin/middlewares/connectMongo');
const User = require('../../admin/models/user');
const AppData = require('../../admin/models/appData');
const RewardHistory = require('../../admin/models/rewardHistory');
const SuperOfferHistory = require('../../admin/models/superOfferHistory');
const ScreenshotProof = require('../../admin/models/screenshotProof');
const { sendNotificationViaApi } = require('../../admin/middlewares/send-notification-api');
const { cryptoMiddleware } = require('../../admin/middlewares/cryptoMiddleware');
const antiReplayMiddleware = require('../../admin/middlewares/antiReplayMiddleware');
const verifyAuthToken = require('../../admin/middlewares/verifyAuthToken');
const verifyAppCheck = require('../../admin/middlewares/verifyAppCheck');
const botSpeedGuard = require('../../admin/middlewares/botSpeedGuard');
const { handleOfferRemovalDeduction } = require('../../services/superOfferDeductionService');
const snapshotService = require('../../services/superOfferSnapshotService');

function isPlainObject(value) {
    return !!value && typeof value === 'object' && !Array.isArray(value);
}

const inFlightSuperOfferLocks = new Set();

function isAlreadyInstalledCheckOn(config) {
    return Boolean(
        config && (
            config.alreadyInstalledCheck === true ||
            config.alreadyInstalledCheck === 'true'
        )
    );
}

function parseNumberOrRange(input, defaultVal = 8) {
    if (typeof input === 'number' && !isNaN(input)) return input;
    const str = String(input || '').trim();
    if (!str) return defaultVal;

    const match = str.match(/^(\d+)\s*-\s*(\d+)$/);
    if (match) {
        const min = parseInt(match[1], 10);
        const max = parseInt(match[2], 10);
        if (min <= max) {
            return Math.floor(Math.random() * (max - min + 1)) + min;
        }
    }

    const num = parseInt(str, 10);
    return !isNaN(num) && num >= 0 ? num : defaultVal;
}

function parseGemsRequired(input, defaultVal = 0) {
    if (typeof input === 'number' && !isNaN(input)) return input >= 0 ? Math.trunc(input) : defaultVal;
    const str = String(input || '').trim();
    if (!str) return defaultVal;

    // Comma-separated list: e.g. "27,28,29" or "27, 28, 29"
    if (str.includes(',')) {
        const parts = str.split(',')
            .map(p => parseInt(p.trim(), 10))
            .filter(n => !isNaN(n) && n >= 0);
        if (parts.length > 0) {
            const randomIndex = Math.floor(Math.random() * parts.length);
            return parts[randomIndex];
        }
    }

    // Range support: e.g. "27-29"
    const rangeMatch = str.match(/^(\d+)\s*-\s*(\d+)$/);
    if (rangeMatch) {
        const min = parseInt(rangeMatch[1], 10);
        const max = parseInt(rangeMatch[2], 10);
        if (min <= max) {
            return Math.floor(Math.random() * (max - min + 1)) + min;
        }
    }

    const singleNum = parseInt(str, 10);
    return !isNaN(singleNum) && singleNum >= 0 ? singleNum : defaultVal;
}

async function getLiveAdminSuperOfferCoins(appName = '') {
    try {
        let appDataDoc = await AppData.findOne({ key: 'appData' }).lean();
        if (!appDataDoc && appName) {
            appDataDoc = await AppData.findOne({ appName }).lean();
        }
        if (!appDataDoc) {
            appDataDoc = await AppData.findOne({}).lean();
        }
        const rawConfig = appDataDoc?.config || appDataDoc || {};
        const cfg = (isPlainObject(rawConfig.superOfferConfig)
            ? rawConfig.superOfferConfig
            : (isPlainObject(appDataDoc?.superOfferConfig) ? appDataDoc.superOfferConfig : {})) || {};

        const activeMethod = Number(cfg.activeMethod) || (cfg.installTask === false ? 1 : 2);
        const baseReward = Number(cfg.reward) || 100;
        const scCoins = Number(cfg.screenshotCoins) || 200;
        const usageSteps = Array.isArray(cfg.usageSteps) ? cfg.usageSteps : [];
        let usageSum = 0;
        for (const step of usageSteps) {
            usageSum += (Number(step.coins) || 0);
        }

        let totalCoins = baseReward;
        if (activeMethod === 1 || activeMethod === 2) {
            totalCoins = baseReward;
        } else if (activeMethod === 3) {
            totalCoins = baseReward + usageSum;
        } else if (activeMethod === 4) {
            totalCoins = baseReward + scCoins + usageSum;
        }
        return { coins: totalCoins, activeMethod, baseReward, scCoins, usageSum, config: cfg };
    } catch (e) {
        return { coins: 100, activeMethod: 1, baseReward: 100, scCoins: 0, usageSum: 0, config: {} };
    }
}

// Reusable function to dispatch "New Super Offer Available! ⚡" notification
async function sendNewSuperOfferNotification({ userId, appName = '', packageName = '', token = '' }) {
    try {
        const sendNotificationViaApi = require('../../admin/middlewares/send-notification-api');
        const liveAdmin = await getLiveAdminSuperOfferCoins(appName);
        const methodTotalCoins = liveAdmin.coins;

        console.log(`🔔 [SuperOfferNotification] Sending "New Super Offer Available" (+${methodTotalCoins} coins) to userId=${userId}`);
        return await sendNotificationViaApi({
            userId: String(userId).trim(),
            token: String(token).trim(),
            title: 'New Super Offer Available! ⚡',
            body: `Complete new tasks & claim +${methodTotalCoins} coins! Tap to explore. 🎁`,
            data: {
                type: 'super_offer',
                packageName: String(packageName || '').trim(),
                appName: String(appName || packageName || 'Super Offer').trim(),
            }
        });
    } catch (err) {
        console.error('⚠️ Error sending New Super Offer Available notification:', err.message);
        return null;
    }
}

// 1. SUPER OFFER VERIFICATION
router.post(['/super-offer-verify', '/verify'], cryptoMiddleware, verifyAuthToken, async (req, res) => {
    try {
        let userId = req.body?.userId || req.headers['user-id'] || req.headers['x-user-id'] || req.query?.userId;
        let appName = req.body?.appName;

        if (!userId) {
            return res.status(400).json({
                success: false,
                message: 'Missing userId'
            });
        }

        await connectMongo();

        const cleanUserId = String(userId || '').trim();
        let userDoc = await User.findOne({
            $or: [
                { userId: cleanUserId },
                { email: cleanUserId.toLowerCase() },
                { gmail: cleanUserId.toLowerCase() }
            ]
        }).lean();
        if (!userDoc) {
            userDoc = { userId: cleanUserId };
        }

        appName = String(appName || userDoc.appName || '').trim();
        let appDataDoc = await AppData.findOne({ key: 'appData' }).lean();
        if (!appDataDoc && appName) {
            appDataDoc = await AppData.findOne({ appName }).lean();
        }
        if (!appDataDoc) {
            appDataDoc = await AppData.findOne({}).lean();
        }

        const rawConfig = appDataDoc?.config || appDataDoc || {};
        const superOfferConfig = isPlainObject(rawConfig.superOfferConfig)
            ? rawConfig.superOfferConfig
            : (isPlainObject(appDataDoc?.superOfferConfig) ? appDataDoc.superOfferConfig : {});

        const now = new Date();
        const istOffset = 5.5 * 60 * 60 * 1000;
        const istNow = new Date(now.getTime() + istOffset);
        const startOfIstDay = new Date(Date.UTC(istNow.getUTCFullYear(), istNow.getUTCMonth(), istNow.getUTCDate(), 0, 0, 0) - istOffset);
        const todayIstDateStr = istNow.toISOString().split('T')[0];

        let limitType = userDoc.superOfferAssignType;
        let userSuperOfferLimit = userDoc.superOfferLimit;
        // Check if user is ALREADY assigned for TODAY (todayIstDateStr and actual superOfferAssignedAt date in IST)
        const assignedIstDateStr = userDoc.superOfferAssignedAt
            ? new Date(new Date(userDoc.superOfferAssignedAt).getTime() + istOffset).toISOString().split('T')[0]
            : '';
        const isSuperOfferAssignedToday = userDoc.superOfferAssignedDateStr === todayIstDateStr && assignedIstDateStr === todayIstDateStr;
        let updateFields = {};

        let effectiveAssignedAt = userDoc.superOfferAssignedAt ? new Date(userDoc.superOfferAssignedAt) : null;

        if (!isSuperOfferAssignedToday) {
            // New Day or re-assigned! Assign fresh Super Offer values from Global superOfferConfig
            limitType = superOfferConfig.limitType || 'hours';
            userSuperOfferLimit = limitType === 'hours'
                ? parseNumberOrRange(superOfferConfig.hoursGap || '8', 8)
                : parseNumberOrRange(superOfferConfig.superOfferDailyLimit || superOfferConfig.dailyLimit || '10', 10);

            // Fresh random Gems Required selection for TODAY
            const freshGemsRequired = parseGemsRequired(superOfferConfig.gemsRequired, 27) || 27;

            effectiveAssignedAt = new Date();
            updateFields.superOfferAssignedAt = effectiveAssignedAt;
            userDoc.superOfferAssignedAt = effectiveAssignedAt;
            updateFields.superOfferAssignType = limitType;
            updateFields.superOfferLimit = userSuperOfferLimit;
            updateFields.superOfferGemsRequired = freshGemsRequired;
            userDoc.superOfferGemsRequired = freshGemsRequired;
            updateFields.superOfferClaimsToday = 0;
            updateFields.lastSuperOfferClaim = null;
            userDoc.lastSuperOfferClaim = null;
            updateFields.superOfferAssignedDateStr = todayIstDateStr;
            updateFields.isSuperOfferUnlocked = false;
            updateFields.superOfferUnlockedAt = null;
            snapshotService.setActiveSnapshot(String(userDoc.userId || cleanUserId), null, 'expired').catch(() => { });

            userDoc.superOfferAssignType = limitType;
            userDoc.superOfferLimit = userSuperOfferLimit;
            userDoc.superOfferGemsRequired = freshGemsRequired;
            userDoc.superOfferClaimsToday = 0;
            userDoc.superOfferAssignedDateStr = todayIstDateStr;
            userDoc.isSuperOfferUnlocked = false;
            userDoc.superOfferUnlockedAt = null;
        } else {
            if (!userSuperOfferLimit) {
                userSuperOfferLimit = limitType === 'hours'
                    ? parseNumberOrRange(superOfferConfig.hoursGap || '8', 8)
                    : parseNumberOrRange(superOfferConfig.superOfferDailyLimit || superOfferConfig.dailyLimit || '10', 10);
            }
            // Already assigned today: If user has 0, 10 (old default), or unset, pick from live admin config (fallback 27)
            if (userDoc.superOfferGemsRequired === undefined || userDoc.superOfferGemsRequired === null || userDoc.superOfferGemsRequired === 0 || userDoc.superOfferGemsRequired === 10) {
                const assignedGems = parseGemsRequired(superOfferConfig.gemsRequired, 27) || 27;
                updateFields.superOfferGemsRequired = assignedGems;
                userDoc.superOfferGemsRequired = assignedGems;
            }
        }

        if (Object.keys(updateFields).length > 0) {
            if (userDoc._id) {
                await User.updateOne({ _id: userDoc._id }, { $set: updateFields }).catch(() => { });
            } else if (cleanUserId) {
                await User.updateOne({ userId: cleanUserId }, { $set: updateFields }).catch(() => { });
            }
        }

        const hoursGap = limitType === 'hours' ? userSuperOfferLimit : parseNumberOrRange(superOfferConfig.hoursGap, 8);
        const dailyLimit = userSuperOfferLimit || 10;

        const targetUids = [cleanUserId];
        if (userDoc.userId && !targetUids.includes(userDoc.userId)) targetUids.push(userDoc.userId);
        if (userDoc.email && !targetUids.includes(userDoc.email)) targetUids.push(userDoc.email);

        // Count active unique Super Offers completed/claimed today (excluding rejected/uninstalled ones)
        const countFromDate = effectiveAssignedAt && effectiveAssignedAt > startOfIstDay ? effectiveAssignedAt : startOfIstDay;

        const isUnlocked = Boolean(userDoc.isSuperOfferUnlocked);
        const needHistoryCount = (userDoc.completedSuperOffers === undefined || userDoc.completedSuperOffers === null || Number(userDoc.completedSuperOffers) === 0);
        const existingLastClaimTs = userDoc.lastSuperOfferClaim ? new Date(userDoc.lastSuperOfferClaim).getTime() : 0;
        const needLatestReward = (limitType !== 'daily' && !existingLastClaimTs);

        const [
            rejectionsToday,
            claimsTodayDocs,
            m4Proofs,
            m4Histories,
            historyCountRes,
            latestRewardRes,
            storedActiveSnapshot
        ] = await Promise.all([
            RewardHistory.find({
                userId: { $in: targetUids },
                provider: { $in: ['Super Offer Rejected', 'Mega Offer Rejected'] },
                createdAt: { $gte: countFromDate }
            }).select('superOfferId offerId').lean(),
            RewardHistory.find({
                userId: { $in: targetUids },
                provider: { $in: ['Super Offer', 'super_offer', 'Super Offer Step 1', 'Super Offer Usage', 'superoffer'] },
                createdAt: { $gte: countFromDate }
            }).select('provider superOfferId offerId packageName').lean(),
            ScreenshotProof.find({
                userId: { $in: targetUids }
            }).select('superOfferId packageName offerId appName status configSnapshot').lean(),
            SuperOfferHistory.find({
                userId: { $in: targetUids },
                $or: [{ activeMethod: 4 }, { stepType: 'screenshot' }]
            }).select('superOfferId packageName').lean(),
            needHistoryCount
                ? RewardHistory.countDocuments({
                    userId: { $in: targetUids },
                    provider: { $in: ['Super Offer', 'super_offer', 'superoffer'] },
                    status: { $ne: 'rejected' }
                })
                : Promise.resolve(0),
            needLatestReward
                ? RewardHistory.findOne({
                    userId: { $in: targetUids },
                    provider: { $in: ['Super Offer', 'Super Offer Usage'] }
                }).sort({ createdAt: -1 }).select('createdAt').lean()
                : Promise.resolve(null),
            isUnlocked
                ? snapshotService.getActiveSnapshot(String(userDoc.userId || cleanUserId))
                : Promise.resolve(null)
        ]);

        const rejectedSoIds = new Set(rejectionsToday.map(r => r.superOfferId || r.offerId).filter(Boolean));

        const method4Offers = new Set();
        m4Proofs.forEach(p => {
            if (p.superOfferId) method4Offers.add(p.superOfferId.trim());
            if (p.packageName) method4Offers.add(p.packageName.trim());
        });
        m4Histories.forEach(h => {
            if (h.superOfferId) method4Offers.add(h.superOfferId.trim());
            if (h.packageName) method4Offers.add(h.packageName.trim());
        });

        // Check which Method 4 offers have ACTUALLY finished all steps
        const completedMethod4Offers = new Set();
        claimsTodayDocs.forEach(c => {
            if (['Super Offer', 'super_offer', 'superoffer'].includes(c.provider)) {
                const soId = (c.superOfferId || c.offerId || c.packageName || '').trim();
                if (soId) completedMethod4Offers.add(soId);
                if (c.packageName) completedMethod4Offers.add(c.packageName.trim());
            }
        });
        m4Proofs.forEach(p => {
            const soId = (p.superOfferId || p.packageName || '').trim();
            if (p.status === 'approved' && soId) {
                const snap = p.configSnapshot;
                const snapUsage = Array.isArray(snap?.usageSteps) ? snap.usageSteps : [];
                const cfgUsage = Array.isArray(superOfferConfig?.usageSteps) ? superOfferConfig.usageSteps : [];
                if (snapUsage.length === 0 && cfgUsage.length === 0) {
                    completedMethod4Offers.add(soId);
                    if (p.packageName) completedMethod4Offers.add(p.packageName.trim());
                }
            }
        });

        const activeUniqueSoIds = new Set();
        claimsTodayDocs.forEach(c => {
            const soId = (c.superOfferId || c.offerId || c.packageName || '').trim();
            if (!soId || rejectedSoIds.has(soId)) return;

            const isThisM4 = method4Offers.has(soId) || (c.packageName && method4Offers.has(c.packageName.trim()));
            if (isThisM4) {
                // If it's Method 4, ONLY count if all steps are completed!
                const isM4Done = completedMethod4Offers.has(soId) || (c.packageName && completedMethod4Offers.has(c.packageName.trim()));
                if (isM4Done) {
                    activeUniqueSoIds.add(soId);
                }
            } else {
                // Other methods (Method 1, 2, 3) remain 100% intact and untouched!
                activeUniqueSoIds.add(soId);
            }
        });

        let superOfferClaimsToday = activeUniqueSoIds.size;
        if (userDoc._id) {
            User.updateOne({ _id: userDoc._id }, { $set: { superOfferClaimsToday } }).catch(() => { });
        }

        let totalCompletedSuperOffers = userDoc.completedSuperOffers !== undefined && userDoc.completedSuperOffers !== null
            ? Number(userDoc.completedSuperOffers)
            : 0;

        if (totalCompletedSuperOffers === 0) {
            totalCompletedSuperOffers = Math.max(historyCountRes || 0, superOfferClaimsToday);
            if (totalCompletedSuperOffers > 0 && userDoc._id) {
                User.updateOne({ _id: userDoc._id }, { $set: { completedSuperOffers: totalCompletedSuperOffers } }).catch(() => { });
            }
        }

        let eligible = true;
        let lastClaimedAt = null;

        if (limitType === 'daily') {
            if (superOfferClaimsToday >= dailyLimit) {
                eligible = false;
            }
        } else {
            let lastClaimTs = existingLastClaimTs;
            if (!lastClaimTs && latestRewardRes && latestRewardRes.createdAt) {
                lastClaimTs = new Date(latestRewardRes.createdAt).getTime();
                if (userDoc._id) {
                    User.updateOne({ _id: userDoc._id }, { $set: { lastSuperOfferClaim: new Date(lastClaimTs) } }).catch(() => { });
                }
            }

            const assignedAtTs = effectiveAssignedAt ? effectiveAssignedAt.getTime() : 0;

            if (lastClaimTs > 0) {
                const isWithinCooldown = (Date.now() - lastClaimTs) < (hoursGap * 60 * 1000);
                if (lastClaimTs >= assignedAtTs && isWithinCooldown) {
                    eligible = false;
                    lastClaimedAt = lastClaimTs;
                }
            }
        }

        // If user already unlocked offer with gems, they must remain eligible until they claim it
        if (isUnlocked) {
            eligible = true;
        }

        // 🔒 Locked Snapshot: If user already unlocked, lock them into their exact unlock snapshot (from SuperOfferSnapshot collection)
        const activeSnapshot = (storedActiveSnapshot && typeof storedActiveSnapshot === 'object')
            ? storedActiveSnapshot
            : null;

        const effectiveConfig = activeSnapshot ? { ...superOfferConfig, ...activeSnapshot } : superOfferConfig;

        // Global values read from effectiveConfig (snapshot if unlocked, live admin config if locked)
        const reward = Number(effectiveConfig.reward !== undefined && effectiveConfig.reward !== null ? effectiveConfig.reward : (userDoc.superOfferReward || 100)) || 100;
        let assignedUserGems = (userDoc.superOfferGemsRequired !== undefined && userDoc.superOfferGemsRequired !== null)
            ? Number(userDoc.superOfferGemsRequired)
            : parseGemsRequired(effectiveConfig.gemsRequired, 27);
        if (assignedUserGems === 0 || assignedUserGems === 10) {
            assignedUserGems = parseGemsRequired(effectiveConfig.gemsRequired, 27) || 27;
        }
        const gemsRequired = isUnlocked && activeSnapshot && activeSnapshot.gemsRequired !== undefined
            ? (Number(activeSnapshot.gemsRequired) || assignedUserGems)
            : assignedUserGems;
        const adsRequired = typeof effectiveConfig.adsRequired === 'boolean' ? effectiveConfig.adsRequired : true;

        // Active Method (1: Direct Ad, 2: Direct Install, 3: Multi-Step Usage, 4: Screenshot + Multi-Step)
        const activeMethod = Number(effectiveConfig.activeMethod) || (effectiveConfig.installTask === false ? 1 : 2);
        const installTask = activeMethod !== 1;
        const superOfferVerificationEnabled = (activeMethod === 3 || activeMethod === 4);
        const screenshotVerificationEnabled = (activeMethod === 4);
        const allowPermission = (effectiveConfig.allowPermission === false || effectiveConfig.allowPermission === 'false' || effectiveConfig.usagePermissionEnabled === false || effectiveConfig.usagePermissionEnabled === 'false') ? false : true;

        const usageDurationSeconds = effectiveConfig.usageDurationSeconds !== undefined && effectiveConfig.usageDurationSeconds !== null
            ? Number(effectiveConfig.usageDurationSeconds)
            : 300;
        const initialUsageSeconds = effectiveConfig.initialUsageSeconds !== undefined && effectiveConfig.initialUsageSeconds !== null
            ? Number(effectiveConfig.initialUsageSeconds)
            : 120;
        const adType = String(effectiveConfig.adType || 'rewarded').toLowerCase();
        const gapMinutes = Number(hoursGap) || 0;
        const usageSteps = (activeMethod === 3 || activeMethod === 4) && Array.isArray(effectiveConfig.usageSteps) ? effectiveConfig.usageSteps : [];
        const screenshotCoins = Number(effectiveConfig.screenshotCoins) || 200;

        // Check if user has an unfinished / pending Method 4 offer (pending screenshot upload or review)
        let hasPendingScreenshotOffer = false;
        let pendingOfferInfo = null;
        if (activeMethod === 4) {
            const allUserHistories = await SuperOfferHistory.find({
                userId: { $in: targetUids }
            })
                .select('stepType status activeMethod isVerificationEnabled packageName superOfferId appName configSnapshot createdAt')
                .sort({ createdAt: -1 })
                .lean();

            const recentHistories = allUserHistories
                .filter(h => h.stepType === 'install' && h.status === 'completed')
                .slice(0, 10);

            if (recentHistories.length > 0) {
                const validProofStatuses = new Set(['pending', 'approved', 'completed', 'rejected']);
                const removedStatuses = new Set(['removed', 'uninstalled', 'deducted']);
                const doneUsageStatuses = new Set(['completed', 'approved', 'skipped']);

                for (const h of recentHistories) {
                    const hMethod = Number(h.activeMethod || (h.configSnapshot && h.configSnapshot.activeMethod) || 0);
                    const hIsMethod4 = hMethod === 4 || h.isVerificationEnabled === true;
                    if (!hIsMethod4) continue;
                    const pkg = (h.packageName || '').trim();
                    if (!pkg || pkg === 'super_offer_app') continue;

                    const soId = (h.superOfferId || '').trim();
                    const hTime = h.createdAt ? new Date(h.createdAt).getTime() : 0;

                    // Check if removed / uninstalled after this offer install (in-memory)
                    const isRemoved = allUserHistories.some(x => {
                        if (!removedStatuses.has(x.status)) return false;
                        const xTime = x.createdAt ? new Date(x.createdAt).getTime() : 0;
                        if (xTime <= hTime) return false;
                        return (soId && x.superOfferId === soId) || x.packageName === pkg || (h.appName && x.appName === h.appName);
                    });
                    if (isRemoved) continue;

                    // ✅ Skip offers whose usage steps are all completed (in-memory)
                    const hSnapSteps = (h.configSnapshot && Array.isArray(h.configSnapshot.usageSteps)) ? h.configSnapshot.usageSteps : usageSteps;
                    if (hSnapSteps.length > 0) {
                        const doneUsageCount = allUserHistories.filter(x =>
                            x.stepType === 'usage' &&
                            doneUsageStatuses.has(x.status) &&
                            (soId ? x.superOfferId === soId : x.packageName === pkg)
                        ).length;
                        if (doneUsageCount >= hSnapSteps.length) continue;
                    }

                    // Check submitted proof in already-fetched m4Proofs (0 extra DB queries)
                    const submittedProof = m4Proofs.find(p => {
                        if (!validProofStatuses.has(p.status)) return false;
                        return (soId && p.superOfferId === soId) ||
                            p.packageName === pkg ||
                            p.offerId === ('super_offer_' + pkg) ||
                            p.offerId === pkg ||
                            (h.appName && p.appName === h.appName);
                    });
                    if (!submittedProof) {
                        hasPendingScreenshotOffer = true;
                        pendingOfferInfo = { packageName: pkg, superOfferId: soId, appName: h.appName || '', installedAt: h.createdAt, snapSteps: hSnapSteps.length };
                        break;
                    }
                }
            }
        }

        // Ensure numeric fields in client config response are numbers, not strings
        const safeConfigForClient = {
            ...effectiveConfig,
            reward: Number(reward) || 100,
            gemsRequired: Number(gemsRequired) || 0,
            activeMethod: Number(activeMethod) || 1,
            superOfferVerificationEnabled: superOfferVerificationEnabled,
            screenshotVerificationEnabled: screenshotVerificationEnabled,
            hoursGap: Number(hoursGap) || 8,
            usageDurationSeconds: Number(usageDurationSeconds) || 300,
            initialUsageSeconds: Number(initialUsageSeconds) || 120,
            screenshotCoins: Number(screenshotCoins) || 200,
            usageSteps: usageSteps,
            gameGems: Number(effectiveConfig.gameGems) || 1,
            installGems: Number(effectiveConfig.installGems) || 5,
            dailyGemsForInstall: Number(effectiveConfig.dailyGemsForInstall) || 2,
            allowPermission: allowPermission,
            usagePermissionEnabled: allowPermission,
        };

        return res.status(200).json({
            success: true,
            eligible: eligible,
            hasPendingScreenshotOffer: hasPendingScreenshotOffer,
            hasPendingOffer: hasPendingScreenshotOffer,
            pendingOfferInfo: pendingOfferInfo,
            reward: reward,
            gemsRequired: gemsRequired,
            adsRequired: adsRequired,
            installTask: installTask,
            activeMethod: activeMethod,
            superOfferVerificationEnabled: superOfferVerificationEnabled,
            screenshotVerificationEnabled: screenshotVerificationEnabled,
            allowPermission: allowPermission,
            usagePermissionEnabled: allowPermission,
            usageDurationSeconds: usageDurationSeconds,
            initialUsageSeconds: initialUsageSeconds,
            adType: adType,
            limitType: limitType,
            hoursGap: hoursGap,
            gapMinutes: gapMinutes,
            dailyLimit: dailyLimit,
            superOfferClaimsToday: superOfferClaimsToday,
            claimsToday: superOfferClaimsToday,
            claimsProgress: `${superOfferClaimsToday} / ${dailyLimit}`,
            completedSuperOffers: totalCompletedSuperOffers,
            lastClaimedAt: lastClaimedAt,
            isUnlocked: isUnlocked,
            usageSteps: usageSteps,
            screenshotCoins: screenshotCoins,
            superOfferConfig: safeConfigForClient,
            message: hasPendingScreenshotOffer
                ? 'Please complete your pending offer below to unlock new tasks.'
                : (eligible ? 'User eligible for Super Offer' : 'Limit reached for Super Offer'),
        });
    } catch (error) {
        console.error('🔥 Server Error in super-offer-verify:', error);
        return res.status(500).json({
            success: false,
            message: 'Internal server error',
            error: String(error?.stack || error?.message || error)
        });
    }
});

// 2. DEDUCT GEMS WHEN UNLOCKING SUPER OFFER (Starts session)
router.post(['/deduct-gems', '/super-offer/deduct-gems', '/reward/super-offer/deduct-gems'], cryptoMiddleware, antiReplayMiddleware, verifyAuthToken, verifyAppCheck, botSpeedGuard({ minIntervalMs: 1500, maxStrikes: 4, actionLabel: 'super_offer_deduct' }), async (req, res) => {
    try {
        let userId = req.userId;
        let gemsRequired = Number(req.body?.gemsRequired) || 0;

        if (!userId) {
            return res.status(400).json({ success: false, message: 'Missing userId' });
        }

        await connectMongo();
        const user = await User.findOne({
            $or: [
                { userId: String(userId).trim() },
                { email: String(userId).trim() },
                { gmail: String(userId).trim() }
            ]
        });

        if (!user) {
            return res.status(404).json({ success: false, message: 'User not found' });
        }
        if (user.isBlocked || user.account_deleted || user.isGuest || user.isAnonymous) {
            return res.status(403).json({ success: false, message: 'Account restricted or guest' });
        }

        const appDataPre = await AppData.findOne().lean();
        const superOfferConfigPre = (appDataPre?.config?.superOfferConfig) || appDataPre?.superOfferConfig || {};
        const configGems = parseGemsRequired(superOfferConfigPre.gemsRequired, 27);
        const serverGemsRequired = Number(user.superOfferGemsRequired) || configGems || 27;
        if (serverGemsRequired > 0) {
            gemsRequired = serverGemsRequired;
        } else {
            gemsRequired = Math.max(0, Math.trunc(gemsRequired));
        }
        if (gemsRequired === 0 || gemsRequired === 10) {
            gemsRequired = configGems || 27;
        }

        const currentGems = Number(user.gems) || 0;
        if (currentGems < gemsRequired) {
            return res.status(400).json({
                success: false,
                message: 'Insufficient gems balance',
                gems: currentGems,
                gemsRequired: gemsRequired
            });
        }

        const istOffset = 5.5 * 60 * 60 * 1000;
        const istNow = new Date(Date.now() + istOffset);
        const todayIstDateStr = istNow.toISOString().split('T')[0];

        const unlockSet = {
            isSuperOfferUnlocked: true,
            superOfferUnlockedAt: new Date(),
            superOfferAssignedDateStr: todayIstDateStr,
            lastActiveAt: new Date(),
        };
        if (!user.superOfferAssignedAt) {
            unlockSet.superOfferAssignedAt = new Date();
        }

        const atomicUnlockedUser = await User.findOneAndUpdate(
            {
                _id: user._id,
                gems: { $gte: gemsRequired },
                isBlocked: { $ne: true },
                account_deleted: { $ne: true },
            },
            {
                $inc: { gems: -gemsRequired },
                $set: unlockSet,
            },
            { new: true }
        );
        if (!atomicUnlockedUser) {
            return res.status(400).json({
                success: false,
                message: 'Insufficient gems balance or account restricted',
                gems: currentGems,
                gemsRequired: gemsRequired
            });
        }
        user.gems = atomicUnlockedUser.gems;

        const orderId = 'SO_DEDUCT_' + Date.now() + '_' + Math.random().toString(36).substring(2, 7);
        const reqAppName = String(req.body?.appName || req.headers['app-name'] || '').trim();
        const finalAppName = reqAppName && !['gamedost', 'game dost'].includes(reqAppName.toLowerCase()) ? reqAppName : '';

        await RewardHistory.create({
            appName: finalAppName,
            userId: user.userId || userId,
            provider: 'Super Offer Unlock',
            coins: 0,
            gems: -gemsRequired,
            rewardType: 'gem',
            orderId: orderId,
            timestamp: new Date(),
            createdAt: new Date(),
        });

        // Build and save configSnapshot at UNLOCK time
        let configSnapshot = null;
        try {
            const appDataDoc = await AppData.findOne();
            const superOfferConfig = (appDataDoc && appDataDoc.config && appDataDoc.config.superOfferConfig)
                ? appDataDoc.config.superOfferConfig
                : (appDataDoc && appDataDoc.superOfferConfig ? appDataDoc.superOfferConfig : {});

            const activeMethod = Number(superOfferConfig.activeMethod) || (superOfferConfig.installTask === false ? 1 : 2);
            const isVerificationEnabled = (activeMethod === 3 || activeMethod === 4);
            const isScreenshotEnabled = (activeMethod === 4);

            configSnapshot = {
                activeMethod: activeMethod,
                superOfferVerificationEnabled: isVerificationEnabled,
                verificationEnabled: isVerificationEnabled,
                screenshotVerificationEnabled: isScreenshotEnabled,
                reward: superOfferConfig.reward !== undefined && superOfferConfig.reward !== null ? Number(superOfferConfig.reward) : 100,
                gemsRequired: gemsRequired,
                unlockGems: gemsRequired,
                unlockedGems: gemsRequired,
                gemsDeducted: gemsRequired,
                adsRequired: typeof superOfferConfig.adsRequired === 'boolean' ? superOfferConfig.adsRequired : true,
                installTask: activeMethod !== 1,
                allowPermission: (superOfferConfig.allowPermission === false || superOfferConfig.allowPermission === 'false' || superOfferConfig.usagePermissionEnabled === false || superOfferConfig.usagePermissionEnabled === 'false') ? false : true,
                usagePermissionEnabled: (superOfferConfig.allowPermission === false || superOfferConfig.allowPermission === 'false' || superOfferConfig.usagePermissionEnabled === false || superOfferConfig.usagePermissionEnabled === 'false') ? false : true,
                usageDurationSeconds: superOfferConfig.usageDurationSeconds !== undefined && superOfferConfig.usageDurationSeconds !== null ? Number(superOfferConfig.usageDurationSeconds) : 300,
                initialUsageSeconds: superOfferConfig.initialUsageSeconds !== undefined && superOfferConfig.initialUsageSeconds !== null ? Number(superOfferConfig.initialUsageSeconds) : 120,
                adType: String(superOfferConfig.adType || 'rewarded').toLowerCase(),
                screenshotCoins: Number(superOfferConfig.screenshotCoins) || 200,
                usageSteps: isVerificationEnabled && Array.isArray(superOfferConfig.usageSteps)
                    ? superOfferConfig.usageSteps.map((st, idx) => ({
                        ...st,
                        stepNumber: Number(st.stepNumber) || (idx + 1),
                        completed: false,
                        isCompleted: false,
                        status: 'pending',
                    }))
                    : [],
                limitType: String(superOfferConfig.limitType || 'hours'),
                hoursGap: Number(superOfferConfig.hoursGap) || 8,
                gapMinutes: Number(superOfferConfig.gapMinutes) || 480,
            };

            // Generate unique superOfferId for this offer session
            const reqPackageName = String(req.body?.packageName || '').trim();
            const freshSuperOfferId = 'SO_' + (reqPackageName ? reqPackageName.replace(/[^a-zA-Z0-9]/g, '').substring(0, 15) : 'app') + '_' + Date.now() + '_' + Math.random().toString(36).substring(2, 6);
            configSnapshot.superOfferId = freshSuperOfferId;
            configSnapshot.packageName = reqPackageName;

            // Close any previous active snapshot, then store this unlock's frozen config in SuperOfferSnapshot collection
            const snapUid = String(user?.userId || userId).trim();
            await snapshotService.setActiveSnapshot(snapUid, null, 'expired');
            await snapshotService.saveSnapshot({
                superOfferId: freshSuperOfferId,
                userId: snapUid,
                userEmail: user?.email || user?.gmail || '',
                packageName: reqPackageName,
                appName: finalAppName,
                snapshot: configSnapshot,
                status: 'active',
                forceStatus: true,
                gemsDeducted: gemsRequired,
                unlockedAt: new Date(),
            });

            // Clean up any empty placeholder records that may have been created previously
            const normalizedUid = String(user?.userId || userId).trim();
            await SuperOfferHistory.deleteMany({
                userId: normalizedUid,
                $or: [{ packageName: '' }, { packageName: null }, { packageName: 'super_offer_app' }]
            });
        } catch (csErr) {
            console.error('Error saving configSnapshot on unlock:', csErr);
        }

        // Track Daily Challenge progress for Super Offer Unlock
        try {
            const { trackDailyChallengeProgress } = require('./dailyChallengeApiRoutes');
            trackDailyChallengeProgress(cleanUserId || userId, 'super_offer_unlock', 1);
        } catch (dcErr) {
            console.error('⚠️ Error tracking daily challenge for super_offer_unlock:', dcErr);
        }

        console.log(`💎 [DeductGems] Deducted ${gemsRequired} gems from userId=${userId}. New gems balance: ${user.gems}`);

        return res.json({
            success: true,
            response: 'success',
            isUnlocked: true,
            superOfferId: configSnapshot?.superOfferId || '',
            message: 'Gems deducted successfully',
            gems: user.gems,
            configSnapshot
        });
    } catch (error) {
        console.error('🔥 Error in /super-offer/deduct-gems:', error);
        return res.status(500).json({ success: false, message: 'Internal server error' });
    }
});

// 3. SUBMIT SUPER OFFER SCREENSHOT PROOF (Method 4)
router.post(['/submit-screenshot', '/super-offer/submit-screenshot', '/reward/super-offer/submit-screenshot'], verifyAuthToken, botSpeedGuard({ minIntervalMs: 1500, maxStrikes: 4, actionLabel: 'super_offer_screenshot' }), async (req, res) => {
    let ssLockKey = '';
    try {
        let userId = req.body?.userId || req.headers['user-id'] || req.headers['x-user-id'] || req.query?.userId;
        const { packageName, appName, imageUrl, coins } = req.body || {};

        if (!userId || !imageUrl || !packageName) {
            return res.status(400).json({ success: false, message: 'Missing required fields' });
        }

        await connectMongo();

        const cleanUserId = String(userId || '').trim();
        const user = await User.findOne({
            $or: [
                { userId: cleanUserId },
                { email: cleanUserId.toLowerCase() },
                { gmail: cleanUserId.toLowerCase() }
            ]
        }).lean();
        const userEmail = user?.email || user?.gmail || '';
        const normalizedUid = String(user?.userId || cleanUserId).trim();
        const reqSoForLock = String(req.body?.superOfferId || '').trim();
        ssLockKey = `ss:${normalizedUid}:${reqSoForLock || String(packageName).trim()}`;
        if (inFlightSuperOfferLocks.has(ssLockKey)) {
            return res.status(429).json({ success: false, message: 'Screenshot upload already in progress. Please wait.' });
        }
        inFlightSuperOfferLocks.add(ssLockKey);

        let savedImageUrl = imageUrl;
        if (imageUrl && (imageUrl.startsWith('data:image/') || imageUrl.length > 500)) {
            try {
                const uploadDir = path.join(__dirname, '../../public/uploads/screenshots');
                if (!fs.existsSync(uploadDir)) {
                    fs.mkdirSync(uploadDir, { recursive: true });
                }
                let ext = '.jpg';
                if (imageUrl.startsWith('data:image/png')) ext = '.png';
                else if (imageUrl.startsWith('data:image/webp')) ext = '.webp';

                const commaIdx = imageUrl.indexOf(',');
                const base64Data = commaIdx !== -1 ? imageUrl.substring(commaIdx + 1) : imageUrl;
                const buffer = Buffer.from(base64Data, 'base64');

                const filename = `proof_so_${Date.now()}_${Math.random().toString(36).substring(2, 8)}${ext}`;
                const filePath = path.join(uploadDir, filename);
                fs.writeFileSync(filePath, buffer);
                savedImageUrl = `/uploads/screenshots/${filename}`;
            } catch (e) {
                console.error('⚠️ Error writing base64 image to disk:', e);
            }
        }

        // Check if user is re-submitting after rejection
        const targetUids = [cleanUserId, normalizedUid];
        if (user?.userId && !targetUids.includes(user.userId)) targetUids.push(user.userId);
        if (user?.email && !targetUids.includes(user.email)) targetUids.push(user.email);
        if (user?.gmail && !targetUids.includes(user.gmail)) targetUids.push(user.gmail);

        // Scope resubmission check to THIS offer session (superOfferId), not whole package history
        let submitSoId = String(req.body?.superOfferId || '').trim();
        if (!submitSoId) {
            const latestInstallForSo = await SuperOfferHistory.findOne({
                userId: { $in: targetUids },
                packageName: String(packageName || '').trim(),
                stepType: 'install'
            }).sort({ createdAt: -1 }).lean();
            submitSoId = String(latestInstallForSo?.superOfferId || '').trim();
        }
        const proofScope = submitSoId
            ? { superOfferId: submitSoId }
            : {
                $or: [
                    { offerId: 'super_offer_' + packageName },
                    { offerId: packageName },
                    { appName: packageName },
                    ...(appName ? [{ appName: appName }] : [])
                ]
            };

        const rejectedProof = await ScreenshotProof.findOne({
            userId: { $in: targetUids },
            ...proofScope,
            status: 'rejected'
        }).lean();

        const alreadyApproved = await ScreenshotProof.findOne({
            userId: { $in: targetUids },
            ...proofScope,
            status: { $in: ['approved', 'completed'] }
        }).lean();

        const appDataForDup = await AppData.findOne({ key: 'appData' }).lean().catch(() => null) || await AppData.findOne({}).lean().catch(() => null);
        const dupCfg = appDataForDup?.config?.superOfferConfig || appDataForDup?.superOfferConfig || {};
        if (isAlreadyInstalledCheckOn(dupCfg)) {
            const dupOtherCompleted = await SuperOfferHistory.findOne({
                $or: [{ userId: { $in: targetUids } }, { userEmail: { $in: targetUids } }],
                packageName: String(packageName || '').trim(),
                ...(submitSoId
                    ? { superOfferId: { $ne: submitSoId, $nin: [''] } }
                    : { stepType: { $in: ['screenshot', 'usage'] } }),
                status: { $in: ['completed', 'approved'] }
            }).lean();
            if (dupOtherCompleted) {
                return res.status(200).json({
                    success: false,
                    alreadyInstalled: true,
                    message: 'Already installed! Please install a new app.',
                });
            }
        }

        const isReSubmissionAfterRejection = Boolean(rejectedProof);
        const isFirstTimeSubmission = !isReSubmissionAfterRejection && !alreadyApproved;
        const shouldSendNewOfferNotif = isFirstTimeSubmission;

        // Retrieve existing install history / snapshot for this offer
        const existingInstallHistory = await SuperOfferHistory.findOne({
            userId: { $in: targetUids },
            packageName: packageName,
            stepType: 'install',
        }).sort({ createdAt: -1 }).lean();

        let effectiveSnapshot = existingInstallHistory?.configSnapshot || await snapshotService.getActiveSnapshot(normalizedUid) || null;
        if (!effectiveSnapshot) {
            try {
                const appDataDoc = await AppData.findOne();
                const globalConfig = (appDataDoc && appDataDoc.config && appDataDoc.config.superOfferConfig)
                    ? appDataDoc.config.superOfferConfig
                    : (appDataDoc && appDataDoc.superOfferConfig ? appDataDoc.superOfferConfig : null);
                if (globalConfig) {
                    effectiveSnapshot = { ...globalConfig, activeMethod: 4 };
                }
            } catch (e) { }
        }
        if (effectiveSnapshot && typeof effectiveSnapshot === 'object') {
            effectiveSnapshot = { ...effectiveSnapshot, activeMethod: 4 };
            if (Array.isArray(effectiveSnapshot.usageSteps)) {
                effectiveSnapshot.usageSteps = effectiveSnapshot.usageSteps.map((st, idx) => ({
                    ...st,
                    stepNumber: Number(st.stepNumber) || (idx + 1),
                    completed: Boolean(st.completed === true || st.isCompleted === true),
                    isCompleted: Boolean(st.completed === true || st.isCompleted === true),
                    status: st.status || ((st.completed === true || st.isCompleted === true) ? 'completed' : 'pending'),
                }));
            }
        }

        const effectiveMethod = 4; // Screenshot proof is strictly Method 4

        let existingPendingProof = await ScreenshotProof.findOne({
            userId: { $in: targetUids },
            ...(submitSoId ? { superOfferId: submitSoId } : {
                $or: [
                    { offerId: 'super_offer_' + packageName },
                    { offerId: packageName },
                    { appName: packageName },
                    ...(appName ? [{ appName: appName }] : [])
                ]
            }),
            status: 'pending'
        });

        let proof;
        if (existingPendingProof) {
            // Update existing pending proof instead of creating duplicate rows!
            existingPendingProof.imageUrl = savedImageUrl;
            existingPendingProof.coins = Number(coins) || existingPendingProof.coins || 0;
            existingPendingProof.appName = appName || packageName || existingPendingProof.appName;
            existingPendingProof.activeMethod = effectiveMethod;
            if (effectiveSnapshot) existingPendingProof.configSnapshot = effectiveSnapshot;
            existingPendingProof.updatedAt = new Date();
            await existingPendingProof.save();
            proof = existingPendingProof;

            // Clean up any extra duplicate pending proofs if user clicked multiple times
            await ScreenshotProof.deleteMany({
                _id: { $ne: existingPendingProof._id },
                userId: { $in: targetUids },
                $or: [
                    { offerId: 'super_offer_' + packageName },
                    { offerId: packageName },
                    { appName: packageName },
                    ...(appName ? [{ appName: appName }] : [])
                ],
                status: 'pending'
            }).catch(() => { });
        } else {
            // Find existing Step 1 Install record for this user & package so screenshot links to the SAME offer session!
            const existingInstall = await SuperOfferHistory.findOne({
                userId: { $in: targetUids },
                packageName: packageName,
                stepType: 'install',
                status: { $in: ['completed', 'in_progress', 'pending'] }
            }).sort({ createdAt: -1 });

            // Save into ScreenshotProof model
            const reqSuperOfferId = String(req.body?.superOfferId || existingInstall?.superOfferId || effectiveSnapshot?.superOfferId || '').trim();
            const freshProofOfferId = reqSuperOfferId || ('SO_' + packageName.replace(/[^a-zA-Z0-9]/g, '').substring(0, 15) + '_' + Date.now() + '_' + Math.random().toString(36).substring(2, 6));

            proof = await ScreenshotProof.create({
                userId: normalizedUid,
                userEmail,
                superOfferId: freshProofOfferId,
                packageName: packageName,
                appName: appName || packageName,
                offerId: 'super_offer_' + packageName,
                offerName: 'Super Offer: ' + (appName || packageName),
                eventName: 'Super Offer Screenshot',
                activeMethod: effectiveMethod,
                configSnapshot: effectiveSnapshot,
                coins: Number(coins) || 0,
                imageUrl: savedImageUrl,
                status: 'pending',
                createdAt: new Date(),
            });
        }

        // Update SuperOfferHistory screenshot step entry
        try {
            const existingInstallForHistory = await SuperOfferHistory.findOne({
                userId: { $in: targetUids },
                packageName: packageName,
                stepType: 'install',
                status: { $in: ['completed', 'in_progress', 'pending'] }
            }).sort({ createdAt: -1 });

            const reqSuperOfferId = String(req.body?.superOfferId || proof?.superOfferId || existingInstallForHistory?.superOfferId || effectiveSnapshot?.superOfferId || '').trim();
            const historyQuery = {
                userId: { $in: targetUids },
                stepType: 'screenshot',
                status: 'pending'
            };
            if (reqSuperOfferId) {
                historyQuery.$or = [
                    { superOfferId: reqSuperOfferId },
                    { packageName: packageName }
                ];
            } else {
                historyQuery.packageName = packageName;
            }

            const existingHistory = await SuperOfferHistory.findOne(historyQuery);

            if (existingHistory) {
                existingHistory.proofImageUrl = savedImageUrl;
                existingHistory.appName = appName || packageName;
                existingHistory.coins = Number(coins) || existingHistory.coins || 0;
                existingHistory.activeMethod = effectiveMethod;
                if (reqSuperOfferId) existingHistory.superOfferId = reqSuperOfferId;
                if (effectiveSnapshot) existingHistory.configSnapshot = effectiveSnapshot;
                existingHistory.updatedAt = new Date();
                await existingHistory.save();

                const deleteFilter = {
                    _id: { $ne: existingHistory._id },
                    userId: { $in: targetUids },
                    stepType: 'screenshot',
                    status: 'pending'
                };
                if (reqSuperOfferId) deleteFilter.superOfferId = reqSuperOfferId;
                else deleteFilter.packageName = packageName;

                await SuperOfferHistory.deleteMany(deleteFilter).catch(() => { });
            } else {
                await SuperOfferHistory.create({
                    userId: String(userId).trim(),
                    userEmail,
                    superOfferId: reqSuperOfferId || proof?.superOfferId || '',
                    packageName,
                    appName: appName || packageName,
                    activeMethod: effectiveMethod,
                    stepNumber: 2,
                    stepName: 'Upload Screenshot Proof',
                    stepType: 'screenshot',
                    status: 'pending',
                    coins: Number(coins) || 0,
                    proofImageUrl: savedImageUrl,
                    isVerificationEnabled: true,
                    configSnapshot: effectiveSnapshot,
                    createdAt: new Date(),
                });
            }
        } catch (sohErr) {
            console.error('⚠️ Error creating SuperOfferHistory record:', sohErr.message);
        }

        const istOffset = 5.5 * 60 * 60 * 1000;
        const now = new Date();
        const istNow = new Date(now.getTime() + istOffset);
        const todayIstDateStr = istNow.toLocaleDateString('en-CA', { timeZone: 'Asia/Kolkata' });

        const currentUser = await User.findOne({
            $or: [{ userId: String(userId).trim() }, { email: String(userId).trim() }]
        });
        let currentClaims = 0;
        if (currentUser) {
            if (currentUser.superOfferClaimsDateStr === todayIstDateStr) {
                currentClaims = Number(currentUser.superOfferClaimsToday) || 0;
            }
        }
        const updatedClaims = isFirstTimeSubmission ? currentClaims + 1 : currentClaims;

        const resetUpdateFields = {
            isSuperOfferUnlocked: false,
            superOfferUnlockedAt: null,
            lastActiveAt: new Date(),
        };
        // Re-assign a fresh random unlock gem cost for the next Super Offer when new offer becomes available
        if (shouldSendNewOfferNotif) {
            try {
                const appDataForGems = await AppData.findOne({ key: 'appData' }).lean() || await AppData.findOne().lean();
                const soCfgForGems = appDataForGems?.config?.superOfferConfig || appDataForGems?.superOfferConfig || {};
                const nextGems = parseGemsRequired(soCfgForGems.gemsRequired, 0);
                if (nextGems > 0) {
                    resetUpdateFields.superOfferGemsRequired = nextGems;
                }
            } catch (_) { }
        }
        // For multi-step offers (Method 3 & 4), limit/cooldown activates only when the whole offer is completed on the final step.

        await User.updateOne(
            { $or: [{ userId: String(userId).trim() }, { email: String(userId).trim() }] },
            { $set: resetUpdateFields }
        );

        // Fetch live admin coins for response and notification
        let methodTotalCoins = 100;
        try {
            const liveAdmin = await getLiveAdminSuperOfferCoins(appName);
            methodTotalCoins = liveAdmin.coins;
        } catch (_) { }

        // 🔔 Send "New Super Offer Available! ⚡" notification
        // Sent on screenshot upload & submit.
        // If rejected and submitted again, DO NOT send notification.
        if (shouldSendNewOfferNotif) {
            try {
                const sendNotifApi = require('../../admin/middlewares/send-notification-api');
                const fn = typeof sendNotifApi === 'function' ? sendNotifApi : sendNotifApi?.sendNotificationViaApi;
                if (typeof fn === 'function') {
                    console.log(`🔔 [SubmitScreenshot] Sending "New Super Offer Available" notification to userId=${normalizedUid}, packageName=${packageName}`);
                    const notifRes = await fn({
                        title: 'New Super Offer Available! ⚡',
                        body: `Complete new tasks & claim +${methodTotalCoins} coins! Tap to explore. 🎁`,
                        userId: normalizedUid,
                        data: {
                            type: 'super_offer',
                            packageName: String(packageName || '').trim(),
                            appName: String(appName || packageName || 'Super Offer').trim(),
                        }
                    }).catch((notifErr) => {
                        console.error('⚠️ Notification error on submit screenshot:', notifErr.message || notifErr);
                        return null;
                    });
                    console.log(`🔔 [SubmitScreenshot] Notification result:`, JSON.stringify(notifRes));
                }
            } catch (notifErr) {
                console.error('⚠️ Notification error on submit screenshot:', notifErr.message || notifErr);
            }
        } else {
            console.log(`ℹ️ [SubmitScreenshot] Skipped notification for userId=${normalizedUid}, packageName=${packageName} (re-submission after rejection or already approved).`);
        }

        // Auto-approve and smart rejection flow if enabled
        try {
            const appDataDoc = await AppData.findOne({ key: 'appData' }).lean() || await AppData.findOne({}).lean();
            const superOfferConfig = appDataDoc?.config?.superOfferConfig || appDataDoc?.superOfferConfig || {};
            const isAutoApprove = superOfferConfig.screenshotApprovalType !== 'manual';

            if (isAutoApprove) {
                // Determine attempt count for this user & package
                const pastProofs = await ScreenshotProof.find({
                    userId: normalizedUid,
                    packageName: packageName,
                    _id: { $ne: proof._id }
                }).sort({ createdAt: 1 });
                const attemptCount = pastProofs.length + 1;

                let targetRejections = 0;
                if (pastProofs.length > 0 && pastProofs[0].targetRejections !== undefined) {
                    targetRejections = Number(pastProofs[0].targetRejections) || 0;
                } else {
                    // Probabilities: 50% -> 0 rejects, 25% -> 1 reject, 25% -> 2 rejects
                    const roll = Math.random() * 100;
                    if (roll >= 50 && roll < 75) {
                        targetRejections = 1;
                    } else if (roll >= 75) {
                        targetRejections = 2;
                    } else {
                        targetRejections = 0;
                    }
                }

                proof.targetRejections = targetRejections;
                proof.attemptCount = attemptCount;

                // Case 1: Rejection Triggered (attemptCount <= targetRejections)
                if (attemptCount <= targetRejections) {
                    let rejectionReason = 'Screenshot is invalid or unclear. Please re-upload.';
                    if (attemptCount === 2 && targetRejections === 2) {
                        rejectionReason = '⚠️ Last chance! Please upload a valid screenshot, otherwise your offer will be canceled.';
                    }

                    proof.status = 'rejected';
                    proof.rejectionReason = rejectionReason;
                    proof.reviewedAt = new Date();
                    proof.reviewedBy = 'system';
                    await proof.save();

                    // Update SuperOfferHistory
                    await SuperOfferHistory.updateOne(
                        { userId: String(userId).trim(), packageName, stepType: 'screenshot', status: 'pending' },
                        { $set: { status: 'rejected', rejectionReason, reviewedAt: new Date(), reviewedBy: 'system' } }
                    ).catch(() => { });

                    // Send Rejection Push Notification (Bina app name ke!)
                    try {
                        const sendNotifApi = require('../../admin/middlewares/send-notification-api');
                        const fn = typeof sendNotifApi === 'function' ? sendNotifApi : sendNotifApi?.sendNotificationViaApi;
                        if (typeof fn === 'function') {
                            fn({
                                userId: normalizedUid,
                                title: 'Proof Verification Rejected ❌',
                                body: `Your proof was rejected: ${rejectionReason}`,
                                data: {
                                    type: 'super_offer_rejected',
                                    packageName: String(packageName).trim(),
                                    rejectionReason: rejectionReason,
                                }
                            }).catch((err) => console.error('⚠️ Rejection Notification Error:', err));
                        }
                    } catch (_) { }

                    return res.status(200).json({
                        success: true,
                        message: 'Proof rejected',
                        status: 'rejected',
                        rejectionReason,
                        proofId: proof._id,
                        imageUrl: savedImageUrl,
                        adminCoins: methodTotalCoins,
                        methodTotalCoins: methodTotalCoins,
                    });
                }

                // Case 2: Approval Triggered (attemptCount > targetRejections)
                let delaySec = 10;
                if (targetRejections === 2) {
                    // 3rd attempt after 2 rejects -> 1 Hour delay!
                    delaySec = 3600;
                } else {
                    const delayStr = superOfferConfig.screenshotAutoApproveDelay || '10-15';
                    const parts = String(delayStr).split('-');
                    const minDelay = parseInt(parts[0]) || 10;
                    const maxDelay = parseInt(parts[1]) || minDelay;
                    delaySec = Math.floor(Math.random() * (maxDelay - minDelay + 1)) + minDelay;
                }

                proof.autoApproveAt = new Date(Date.now() + delaySec * 1000);
                await proof.save();

                setTimeout(async () => {
                    await executeAutoApproval(proof._id, superOfferConfig);
                }, delaySec * 1000);
            }
        } catch (e) {
            console.error('⚠️ Error initializing auto-approve:', e);
        }

        return res.status(200).json({
            success: true,
            superOfferId: proof?.superOfferId || '',
            message: 'Proof submitted successfully',
            proofId: proof._id,
            imageUrl: (savedImageUrl && savedImageUrl.startsWith('data:')) ? 'uploaded' : savedImageUrl,
            adminCoins: methodTotalCoins,
            methodTotalCoins: methodTotalCoins,
        });
    } catch (error) {
        console.error('🔥 Error in /super-offer/submit-screenshot:', error);
        return res.status(500).json({ success: false, message: 'Internal server error' });
    } finally {
        if (ssLockKey) inFlightSuperOfferLocks.delete(ssLockKey);
    }
});

// Helper: Execute Auto-Approval for a ScreenshotProof
async function executeAutoApproval(proofId, config) {
    const autoLockKey = `auto:${String(proofId)}`;
    if (inFlightSuperOfferLocks.has(autoLockKey)) return;
    inFlightSuperOfferLocks.add(autoLockKey);
    try {
        await connectMongo();
        const existingProof = await ScreenshotProof.findById(proofId).lean();
        if (!existingProof || existingProof.status !== 'pending') return;

        let rewardCoins = Number(existingProof.coins) || 0;
        if (rewardCoins <= 0) {
            rewardCoins = Number(config?.screenshotCoins) || 200;
        }

        const activeProof = await ScreenshotProof.findOneAndUpdate(
            { _id: proofId, status: 'pending' },
            {
                $set: {
                    status: 'approved',
                    coins: rewardCoins,
                    reviewedAt: new Date(),
                    reviewedBy: 'system'
                }
            },
            { new: true }
        );
        if (!activeProof) return;

        // Safety: Auto-cleanup any remaining duplicate pending proofs for the SAME user and offer
        try {
            const targetUserIds = [activeProof.userId, String(activeProof.userId).trim(), ...(activeProof.userEmail ? [activeProof.userEmail] : [])].filter(Boolean);
            const offerConditions = [
                ...(activeProof.superOfferId ? [{ superOfferId: activeProof.superOfferId }] : []),
                ...(activeProof.packageName ? [{ packageName: activeProof.packageName }] : []),
                ...(activeProof.offerId ? [{ offerId: activeProof.offerId }] : [])
            ];
            if (targetUserIds.length > 0 && offerConditions.length > 0) {
                await ScreenshotProof.deleteMany({
                    _id: { $ne: activeProof._id },
                    userId: { $in: targetUserIds },
                    $or: offerConditions,
                    status: 'pending'
                });
            }
        } catch (_) { }

        // Update SuperOfferHistory screenshot step
        try {
            const targetUserIds = [activeProof.userId, String(activeProof.userId).trim(), ...(activeProof.userEmail ? [activeProof.userEmail] : [])].filter(Boolean);
            const histConditions = [
                ...(activeProof.superOfferId ? [{ superOfferId: activeProof.superOfferId }] : []),
                ...(activeProof.packageName ? [{ packageName: activeProof.packageName }, { offerId: 'super_offer_' + activeProof.packageName }, { offerId: activeProof.packageName }] : []),
                ...(activeProof.offerId ? [{ offerId: activeProof.offerId }] : [])
            ];
            if (targetUserIds.length > 0 && histConditions.length > 0) {
                await SuperOfferHistory.updateMany(
                    {
                        userId: { $in: targetUserIds },
                        $or: histConditions,
                        stepType: 'screenshot'
                    },
                    {
                        $set: {
                            status: 'approved',
                            coins: rewardCoins,
                            reviewedAt: new Date(),
                            reviewedBy: 'system',
                            completedAt: new Date()
                        }
                    }
                );
            }
        } catch (_) { }

        // Credit coins to user
        const updatedUser = await User.findOneAndUpdate(
            {
                $or: [
                    { userId: activeProof.userId },
                    { userId: String(activeProof.userId).trim() },
                    ...(activeProof.userEmail ? [{ email: activeProof.userEmail }, { gmail: activeProof.userEmail }] : [])
                ]
            },
            { $inc: { coins: rewardCoins, totalCoins: rewardCoins } },
            { new: true }
        );

        if (updatedUser) {
            await RewardHistory.create({
                appName: activeProof.appName || updatedUser.appName || 'Super Offer',
                userId: updatedUser.userId || activeProof.userId,
                provider: 'Super Offer Proof',
                coins: rewardCoins,
                gems: 0,
                rewardType: 'coin',
                orderId: 'SOP_AUTO_' + Date.now() + '_' + Math.random().toString(36).substring(2, 6),
                offerId: activeProof.superOfferId || activeProof.offerId || null,
                superOfferId: activeProof.superOfferId || null,
                createdAt: new Date(),
            });

            // If Method 4 has NO usage steps configured, proof approval is the FINAL step!
            // If usage steps exist, the offer completes only when user finishes the final usage step.
            try {
                const snap = activeProof.configSnapshot;
                const snapUsage = Array.isArray(snap?.usageSteps) ? snap.usageSteps : [];
                const cfgUsage = Array.isArray(config?.usageSteps) ? config.usageSteps : [];
                const hasUsageSteps = snapUsage.length > 0 || cfgUsage.length > 0;
                if (!hasUsageSteps) {
                    const now = new Date();
                    const istOffset = 5.5 * 60 * 60 * 1000;
                    const istNow = new Date(now.getTime() + istOffset);
                    const todayIstDateStr = istNow.toISOString().split('T')[0];
                    await User.updateOne(
                        { _id: updatedUser._id },
                        {
                            $set: {
                                isSuperOfferUnlocked: false,
                                superOfferUnlockedAt: null,
                                lastSuperOfferClaim: now,
                                superOfferAssignedDateStr: todayIstDateStr
                            },
                            $inc: {
                                completedSuperOffers: 1,
                                superOfferClaimsToday: 1
                            }
                        }
                    ).catch(() => { });
                    await snapshotService.saveSnapshot({ superOfferId: activeProof.superOfferId, userId: updatedUser.userId, status: 'completed', forceStatus: true }).catch(() => { });

                    // Track Daily Challenge progress for Super Offer All Steps
                    try {
                        const { trackDailyChallengeProgress } = require('./dailyChallengeApiRoutes');
                        const targetUid = String(updatedUser.userId || activeProof.userId).trim();
                        trackDailyChallengeProgress(targetUid, 'super_offer_all_steps', 1);
                        trackDailyChallengeProgress(targetUid, 'super_offer', 1);
                    } catch (dcErr) {
                        console.error('⚠️ Error tracking daily challenge for super_offer_all_steps on proof approve:', dcErr);
                    }
                }
            } catch (_) { }

            // Send push notification when approved (Bina app name ke!)
            try {
                const sendNotifApi = require('../../admin/middlewares/send-notification-api');
                const fn = typeof sendNotifApi === 'function' ? sendNotifApi : sendNotifApi?.sendNotificationViaApi;
                if (typeof fn === 'function') {
                    fn({
                        userId: String(activeProof.userId).trim(),
                        title: 'Super Offer Approved! 🎉',
                        body: `Your Super Offer was approved! +${rewardCoins} Coins added to your wallet.`,
                        data: {
                            type: 'super_offer',
                            packageName: String(activeProof.packageName).trim(),
                            coins: String(rewardCoins),
                        }
                    }).catch((err) => console.error('⚠️ Approval Notification Error:', err));
                }
            } catch (_) { }
        }
    } catch (err) {
        console.error('🔥 Error in executeAutoApproval:', err);
    } finally {
        inFlightSuperOfferLocks.delete(autoLockKey);
    }
}

// Background Cron: Auto-process any pending proofs that are due for approval (e.g. after 1 hour or server restart)
setInterval(async () => {
    try {
        await connectMongo();
        const overdue = await ScreenshotProof.find({
            status: 'pending',
            autoApproveAt: { $ne: null, $lte: new Date() }
        }).limit(20);

        for (const p of overdue) {
            await executeAutoApproval(p._id);
        }
    } catch (_) { }
}, 60000);

// 4. GET SUPER OFFER SCREENSHOT PROOF STATUS
router.post(['/proof-status', '/super-offer/proof-status', '/reward/super-offer/proof-status'], cryptoMiddleware, verifyAuthToken, async (req, res) => {
    try {
        let userId = req.body?.userId || req.headers['user-id'] || req.headers['x-user-id'] || req.query?.userId;
        const { packageName } = req.body || {};

        if (!userId || !packageName) {
            return res.status(400).json({ success: false, message: 'Missing userId or packageName' });
        }
        console.log('🔍 [/proof-status] Incoming request:', { userId, packageName, superOfferId: req.body?.superOfferId });

        const cleanUserId = String(userId || '').trim();
        const user = await User.findOne({
            $or: [
                { userId: cleanUserId },
                { email: cleanUserId.toLowerCase() },
                { gmail: cleanUserId.toLowerCase() }
            ]
        }).lean();
        const targetUids = [cleanUserId];
        if (user?.userId && !targetUids.includes(user.userId)) targetUids.push(user.userId);
        if (user?.email && !targetUids.includes(user.email)) targetUids.push(user.email);
        if (user?.gmail && !targetUids.includes(user.gmail)) targetUids.push(user.gmail);

        const reqSoId = String(req.body?.superOfferId || '').trim();
        const activeSnapshot = await snapshotService.getActiveSnapshot(String(user?.userId || cleanUserId)) || null;
        const isSnapPkgMatch = Boolean(activeSnapshot && (
            (activeSnapshot.packageName && activeSnapshot.packageName.trim().toLowerCase() === packageName.trim().toLowerCase()) ||
            (activeSnapshot.appName && activeSnapshot.appName.trim().toLowerCase() === packageName.trim().toLowerCase())
        ));
        const currentSoId = reqSoId || (isSnapPkgMatch ? String(activeSnapshot?.superOfferId || '').trim() : '');

        const userFilter = {
            $or: [
                { userId: { $in: targetUids } },
                { userEmail: { $in: targetUids } }
            ]
        };
        const packageFilter = {
            $or: [
                { packageName: packageName },
                { offerId: 'super_offer_' + packageName },
                { offerId: packageName },
                { appName: packageName }
            ]
        };

        let proof = null;
        if (currentSoId) {
            proof = await ScreenshotProof.findOne({
                $and: [
                    userFilter,
                    packageFilter,
                    { superOfferId: currentSoId }
                ]
            }).sort({ createdAt: -1 }).lean();
        }

        // Fallback: If not found with exact currentSoId, only look for proofs created for THIS current attempt
        // (i.e. created around or after the latest Step 1 install was started, never from old completed sessions)!
        if (!proof) {
            const currentInstall = await SuperOfferHistory.findOne({
                $and: [
                    userFilter,
                    packageFilter,
                    { stepType: 'install' }
                ]
            }).sort({ createdAt: -1 }).lean();

            // A valid proof for this attempt must be created after this install started (with 2 min buffer)
            const minProofTime = currentInstall?.createdAt ? new Date(new Date(currentInstall.createdAt).getTime() - 120000) : null;
            const timeFilter = minProofTime ? { createdAt: { $gte: minProofTime } } : {};

            proof = await ScreenshotProof.findOne({
                $and: [
                    userFilter,
                    packageFilter,
                    timeFilter
                ]
            }).sort({ createdAt: -1 }).lean();

            // Secondary fallback to SuperOfferHistory in case of any latency or session variance
            if (!proof) {
                const baseHistConditions = [
                    userFilter,
                    {
                        $or: [
                            { packageName: packageName },
                            { appName: packageName }
                        ]
                    },
                    { stepType: 'screenshot' },
                    timeFilter
                ];
                let histProof = null;
                if (currentSoId) {
                    histProof = await SuperOfferHistory.findOne({
                        $and: [
                            userFilter,
                            {
                                $or: [
                                    { packageName: packageName },
                                    { appName: packageName }
                                ]
                            },
                            { stepType: 'screenshot' },
                            { superOfferId: currentSoId }
                        ]
                    }).sort({ createdAt: -1 }).lean();
                }
                if (!histProof) {
                    histProof = await SuperOfferHistory.findOne({
                        $and: baseHistConditions
                    }).sort({ createdAt: -1 }).lean();
                }
                if (histProof) {
                    proof = {
                        _id: histProof._id,
                        superOfferId: histProof.superOfferId || currentSoId,
                        imageUrl: histProof.proofImageUrl,
                        status: histProof.status || 'pending',
                        coins: histProof.coins || 0,
                        rejectionReason: histProof.rejectionReason || '',
                        reviewedAt: histProof.reviewedAt || null,
                        createdAt: histProof.createdAt,
                        configSnapshot: histProof.configSnapshot
                    };
                }
            }
        }

        const effectiveSoId = (proof && proof.superOfferId) ? proof.superOfferId : currentSoId;
        const effectiveSnapshot = proof?.configSnapshot || (isSnapPkgMatch ? activeSnapshot : null) || null;
        const snapshotSteps = (effectiveSnapshot && Array.isArray(effectiveSnapshot.usageSteps)) ? effectiveSnapshot.usageSteps : [];

        const completedIndicesSet = new Set();
        const usageConditions = [
            { userId: { $in: targetUids } },
            { stepType: 'usage' },
            { status: { $in: ['completed', 'approved', 'skipped'] } }
        ];
        if (effectiveSoId) {
            usageConditions.push({ superOfferId: effectiveSoId });
        } else {
            usageConditions.push({
                $or: [{ packageName: packageName }, { appName: packageName }]
            });
        }
        let usageHistories = await SuperOfferHistory.find({ $and: usageConditions }).lean();
        if (usageHistories.length === 0 && effectiveSoId) {
            usageHistories = await SuperOfferHistory.find({
                userId: { $in: targetUids },
                $or: [{ packageName: packageName }, { appName: packageName }],
                stepType: 'usage',
                status: { $in: ['completed', 'approved', 'skipped'] }
            }).lean();
        }
        usageHistories.forEach(h => completedIndicesSet.add((Number(h.stepNumber) || 1) - 1));
        snapshotSteps.forEach((st, idx) => {
            if (st.completed === true || st.isCompleted === true || st.status === 'completed' || st.status === 'skipped') {
                completedIndicesSet.add(idx);
            }
        });
        const completedStepIndices = Array.from(completedIndicesSet);

        if (!proof) {
            console.log('🔍 [/proof-status] Returning NONE for pkg:', packageName, 'userId:', userId);
            return res.json({ success: true, status: 'none', proof: null, completedStepIndices });
        }

        console.log('🔍 [/proof-status] Returning APPROVED/FOUND status:', proof.status, 'for pkg:', packageName, 'userId:', userId);

        const isApprovedStatus = proof.status === 'approved' || proof.status === 'completed';
        const reviewedMs = new Date(proof.reviewedAt || proof.updatedAt || proof.createdAt || 0).getTime();
        const isAlreadyInUsagePhase = isApprovedStatus && (
            completedStepIndices.length > 0 ||
            (!isNaN(reviewedMs) && reviewedMs > 0 && (Date.now() - reviewedMs) > 45000)
        );

        return res.json({
            success: true,
            status: isAlreadyInUsagePhase ? null : proof.status,
            proofStatus: proof.status,
            completedStepIndices: Array.from(new Set(completedStepIndices)),
            proof: {
                id: proof._id,
                imageUrl: proof.imageUrl,
                status: proof.status,
                coins: proof.coins,
                rejectionReason: proof.rejectionReason || '',
                reviewedAt: proof.reviewedAt,
                createdAt: proof.createdAt,
            }
        });
    } catch (error) {
        console.error('🔥 Error in /super-offer/proof-status:', error);
        return res.status(500).json({ success: false, message: 'Internal server error' });
    }
});

// 5. GET ACTIVE / PENDING OFFERS FOR USER
router.post(['/user-pending-offers', '/super-offer/user-pending-offers', '/reward/super-offer/user-pending-offers'], cryptoMiddleware, verifyAuthToken, async (req, res) => {
    try {
        let userId = req.body?.userId || req.headers['user-id'] || req.headers['x-user-id'] || req.query?.userId;
        if (!userId) {
            return res.status(400).json({ success: false, message: 'Missing userId' });
        }

        await connectMongo();
        const trimmedUid = String(userId).trim();

        const user = await User.findOne({ $or: [{ userId: trimmedUid }, { email: trimmedUid }, { gmail: trimmedUid }] }).lean();
        const uidList = [trimmedUid];
        if (user) {
            if (user.userId) uidList.push(String(user.userId).trim());
            if (user.email) uidList.push(user.email);
            if (user.gmail) uidList.push(user.gmail);
        }

        const histories = await SuperOfferHistory.find({
            $or: [{ userId: { $in: uidList } }, { userEmail: { $in: uidList } }]
        }).sort({ createdAt: -1 }).lean();

        const proofs = await ScreenshotProof.find({
            $or: [{ userId: { $in: uidList } }, { userEmail: { $in: uidList } }]
        }).sort({ createdAt: -1 }).lean();

        // Group by superOfferId or package (so multiple attempts of the same package get separate entries)
        const appMap = new Map();
        histories.forEach(h => {
            const pkg = (h.packageName || '').trim();
            if (!pkg || pkg === 'super_offer_app') return;
            const soId = (h.superOfferId || '').trim();
            // Group key: if superOfferId exists, use it; else fallback to package name for legacy running users!
            const groupKey = soId || pkg;
            let targetGroupKey = groupKey;
            if (!appMap.has(targetGroupKey)) {
                for (const [key, existingApp] of appMap.entries()) {
                    // Distinct session isolation: If either this record or existing entry has a specific superOfferId,
                    // they can ONLY merge if their superOfferIds match! Never merge across different offer attempts.
                    if (existingApp.superOfferId && soId && existingApp.superOfferId !== soId) continue;
                    if (existingApp.superOfferId && !soId) continue;
                    if (!existingApp.superOfferId && soId) continue;

                    if (existingApp.packageName === pkg) {
                        targetGroupKey = key;
                        break;
                    }
                }
            }

            const isInstall = h.stepType === 'install';
            const isScreenshot = h.stepType === 'screenshot';
            let histMethod = Number(h.activeMethod || (h.configSnapshot && h.configSnapshot.activeMethod) || 0);
            if (isScreenshot && histMethod < 4) histMethod = 4;
            const isVerif = histMethod === 4 || (h.configSnapshot && Number(h.configSnapshot.activeMethod) === 4) || isScreenshot;

            if (!appMap.has(targetGroupKey)) {
                appMap.set(targetGroupKey, {
                    superOfferId: soId || ('SO_' + pkg.replace(/[^a-zA-Z0-9]/g, '') + '_' + (h.installedAt ? new Date(h.installedAt).getTime() : (h.createdAt ? new Date(h.createdAt).getTime() : Date.now()))),
                    packageName: pkg,
                    appName: h.appName || pkg,
                    activeMethod: histMethod,
                    isVerificationEnabled: isVerif,
                    configSnapshot: h.configSnapshot || null,
                    coins: isInstall ? (Number(h.coins) || 0) : 0,
                    status: h.status || 'in_progress',
                    step1Claimed: isInstall && (h.status === 'completed' || h.status === 'in_progress'),
                    proofSubmitted: false,
                    proofStatus: 'not_submitted',
                    proofImageUrl: '',
                    installedAt: h.installedAt ? new Date(h.installedAt).getTime() : (h.createdAt ? new Date(h.createdAt).getTime() : Date.now()),
                    savedAt: (h.createdAt ? new Date(h.createdAt).getTime() : Date.now()),
                });
            }
            const app = appMap.get(targetGroupKey);
            if (histMethod > 0) {
                if (histMethod === 4 || !app.activeMethod || app.activeMethod < histMethod) {
                    app.activeMethod = histMethod;
                }
            }
            if (isVerif) {
                app.isVerificationEnabled = true;
                app.activeMethod = 4;
            }
            if (h.configSnapshot && (!app.configSnapshot || Object.keys(app.configSnapshot).length === 0)) {
                app.configSnapshot = h.configSnapshot;
            }
            if (isInstall) {
                if (h.status === 'completed' || h.status === 'in_progress') {
                    app.step1Claimed = true;
                }
                if (h.coins && Number(h.coins) > 0) {
                    app.coins = Number(h.coins);
                }
            }
            if (h.status === 'removed' || h.stepType === 'removed' || h.status === 'uninstalled' || h.status === 'deducted' || h.stepType === 'deduction') {
                app.status = 'removed';
                app.isRemoved = true;
            }
            if (h.stepType === 'screenshot') {
                const isHistApproved = h.status === 'approved' || h.status === 'completed';
                if (isHistApproved) {
                    app.proofStatus = 'approved';
                    app.rejectionReason = '';
                    app.proofSubmitted = true;
                } else if (app.proofStatus !== 'approved' && !app.hasProcessedHistoryScreenshot) {
                    app.hasProcessedHistoryScreenshot = true;
                    app.proofSubmitted = true;
                    app.proofStatus = h.status;
                    app.proofImageUrl = h.proofImageUrl || '';
                    app.rejectionReason = (h.status === 'rejected') ? (h.rejectionReason || '') : '';
                }
            }
        });

        const sortedPendingProofs = [...proofs].sort((a, b) => new Date(b.createdAt || 0) - new Date(a.createdAt || 0));

        sortedPendingProofs.forEach(p => {
            const rawOfferId = (p.offerId || '').trim();
            const pkgFromOffer = rawOfferId ? rawOfferId.replace('super_offer_', '') : '';
            const pkg = (p.packageName || pkgFromOffer).trim();
            const appNameFromProof = (p.appName || '').trim();
            const soId = (p.superOfferId || '').trim();
            const groupKey = soId || pkg;
            let targetGroupKey = groupKey;

            if (!appMap.has(targetGroupKey)) {
                if (soId) {
                    for (const [key, existingApp] of appMap.entries()) {
                        if (existingApp.superOfferId === soId) {
                            targetGroupKey = key;
                            break;
                        }
                    }
                }
                if (!appMap.has(targetGroupKey)) {
                    const pTime = new Date(p.createdAt || Date.now()).getTime();
                    for (const [key, existingApp] of appMap.entries()) {
                        if (existingApp.superOfferId && soId && existingApp.superOfferId !== soId) continue;
                        if (existingApp.superOfferId && !soId) continue;
                        if (!existingApp.superOfferId && soId) continue;

                        if (existingApp.packageName === pkg) {
                            const existingTime = Number(existingApp.installedAt || existingApp.savedAt || 0);
                            const diffMinutes = Math.abs(pTime - existingTime) / (1000 * 60);
                            if (diffMinutes <= 15 && existingApp.status !== 'removed' && existingApp.status !== 'uninstalled') {
                                targetGroupKey = key;
                                break;
                            }
                        }
                    }
                }
            }
            if (p.status === 'uninstalled' || p.status === 'removed') {
                for (const [key, existingApp] of appMap.entries()) {
                    const soMatch = Boolean(soId && existingApp.superOfferId === soId);
                    const neitherHasSoId = !soId && !existingApp.superOfferId;
                    const pkgMatch = neitherHasSoId && Boolean(pkg && existingApp.packageName === pkg);
                    if (soMatch || pkgMatch) {
                        existingApp.status = 'removed';
                        existingApp.isRemoved = true;
                    }
                }
                return;
            }
            const isApproved = p.status === 'approved' || p.status === 'completed';

            if (pkg && !appMap.has(targetGroupKey)) {
                // If this proof itself was uninstalled/removed/rejected, NEVER resurrect it into appMap!
                if (p.status === 'uninstalled' || p.status === 'removed' || p.status === 'rejected') {
                    return;
                }
                // Check if this proof's superOfferId or package was marked uninstalled in histories
                const isProofHistoryUninstalled = histories.some(h => {
                    const hSo = (h.superOfferId || '').trim();
                    const hStatus = (h.status || '').toLowerCase();
                    const isUninst = (hStatus === 'uninstalled' || hStatus === 'removed' || hStatus === 'deducted' || h.stepType === 'deduction');
                    if (!isUninst) return false;
                    if (soId && hSo) return soId === hSo;
                    return false;
                });
                if (isProofHistoryUninstalled) {
                    return;
                }

                appMap.set(targetGroupKey, {
                    superOfferId: soId || ('SO_' + pkg.replace(/[^a-zA-Z0-9]/g, '') + '_' + (p.createdAt ? new Date(p.createdAt).getTime() : Date.now())),
                    packageName: pkg,
                    appName: appNameFromProof || pkg,
                    activeMethod: 4,
                    isVerificationEnabled: true,
                    configSnapshot: p.configSnapshot || null,
                    coins: Number(p.coins) || 0,
                    status: p.status || 'in_progress',
                    step1Claimed: true,
                    proofSubmitted: true,
                    proofStatus: isApproved ? 'approved' : (p.status || 'pending'),
                    proofImageUrl: p.imageUrl || '',
                    rejectionReason: (p.status === 'rejected' && !isApproved) ? (p.rejectionReason || '') : '',
                    proofReviewedAt: p.reviewedAt || p.updatedAt || null,
                    proofCreatedAt: p.createdAt || null,
                    installedAt: p.createdAt ? new Date(p.createdAt).getTime() : Date.now(),
                    savedAt: p.createdAt ? new Date(p.createdAt).getTime() : Date.now(),
                });
            }

            for (const [key, app] of appMap.entries()) {
                const soMatch = Boolean(soId && app.superOfferId && app.superOfferId === soId);
                const neitherHasSoId = !soId && !app.superOfferId;
                const pkgMatch = neitherHasSoId && Boolean(pkg && (app.packageName?.toLowerCase() === pkg.toLowerCase() ||
                    key === targetGroupKey ||
                    (key === pkg || key === pkgFromOffer) ||
                    (appNameFromProof && (key === appNameFromProof || app.appName?.toLowerCase() === appNameFromProof.toLowerCase()))));
                if (soMatch || pkgMatch) {
                    app.isVerificationEnabled = true;
                    if (p.status !== 'removed' && p.status !== 'uninstalled') {
                        app.proofSubmitted = true;
                    }

                    if (app.proofStatus === 'approved') {
                        app.rejectionReason = '';
                    } else if (isApproved) {
                        app.proofStatus = 'approved';
                        app.rejectionReason = '';
                        if (p.imageUrl) app.proofImageUrl = p.imageUrl;
                    } else if (!app.hasProcessedProof) {
                        app.hasProcessedProof = true;
                        app.proofStatus = p.status;
                        if (p.status === 'removed') {
                            app.status = 'removed';
                            app.isRemoved = true;
                        }
                        app.proofImageUrl = p.imageUrl || '';
                        app.rejectionReason = (p.status === 'rejected') ? (p.rejectionReason || '') : '';
                        app.proofReviewedAt = p.reviewedAt || p.updatedAt || null;
                        app.proofCreatedAt = p.createdAt || null;
                    }
                }
            }
        });

        let appDataDoc = await AppData.findOne({ key: 'appData' }).lean().catch(() => null);
        if (!appDataDoc) appDataDoc = await AppData.findOne({}).lean().catch(() => null);
        const globalSuperOfferConfig = (appDataDoc && appDataDoc.config && appDataDoc.config.superOfferConfig)
            ? appDataDoc.config.superOfferConfig
            : (appDataDoc && appDataDoc.superOfferConfig ? appDataDoc.superOfferConfig : {});
        const liveSteps = (Array.isArray(globalSuperOfferConfig.usageSteps) && globalSuperOfferConfig.usageSteps.length > 0)
            ? globalSuperOfferConfig.usageSteps
            : [];
        const globalActiveMethod = Number(globalSuperOfferConfig.activeMethod || (appDataDoc && appDataDoc.superOfferMethod) || 1);
        const dupCheckEnabled = isAlreadyInstalledCheckOn(globalSuperOfferConfig);

        // Track completed/approved superOfferIds per packageName when alreadyInstalledCheck is ON
        const completedPackagesBySoId = new Map();
        if (dupCheckEnabled) {
            histories.forEach(h => {
                const hPkg = String(h.packageName || '').trim().toLowerCase();
                if (!hPkg || hPkg === 'super_offer_app') return;
                const st = String(h.status || '').toLowerCase();
                const sType = String(h.stepType || '').toLowerCase();
                if ((st === 'completed' || st === 'approved') && !['removed', 'uninstalled', 'deduction'].includes(sType)) {
                    if (!completedPackagesBySoId.has(hPkg)) completedPackagesBySoId.set(hPkg, new Set());
                    completedPackagesBySoId.get(hPkg).add(String(h.superOfferId || '').trim());
                }
            });
            proofs.forEach(p => {
                const pPkg = String(p.packageName || '').trim().toLowerCase();
                if (!pPkg) return;
                const st = String(p.status || '').toLowerCase();
                if (st === 'approved' || st === 'completed') {
                    if (!completedPackagesBySoId.has(pPkg)) completedPackagesBySoId.set(pPkg, new Set());
                    completedPackagesBySoId.get(pPkg).add(String(p.superOfferId || '').trim());
                }
            });
        }

        const pendingOffers = [];

        appMap.forEach(app => {
            const appHistories = histories.filter(h => {
                const appSoId = (app.superOfferId || '').trim();
                const hSoId = (h.superOfferId || '').trim();
                if (appSoId && hSoId) {
                    return hSoId === appSoId;
                }
                if (appSoId || hSoId) {
                    return false;
                }
                const pkgMatches = (h.packageName && h.packageName === app.packageName);
                const nameMatches = (h.appName && (h.appName === app.appName || h.appName === app.packageName));
                return pkgMatches || nameMatches;
            });

            const appTime = Number(app.installedAt || app.savedAt || (app.proofCreatedAt ? new Date(app.proofCreatedAt).getTime() : 0) || 0);

            const isPackageUninstalled = histories.some(h => {
                const hPkg = (h.packageName || '').trim().toLowerCase();
                const aPkg = (app.packageName || '').trim().toLowerCase();
                const hName = (h.appName || '').trim().toLowerCase();
                const aName = (app.appName || '').trim().toLowerCase();
                const matches = (hPkg && aPkg && hPkg === aPkg) || (hName && aName && hName === aName);
                if (!matches) return false;

                const isUninstStatus = (h.status === 'uninstalled' || h.stepType === 'uninstalled' || h.status === 'deducted' || h.stepType === 'deduction');
                if (!isUninstStatus) return false;

                const appSoId = (app.superOfferId || '').trim();
                const hSoId = (h.superOfferId || '').trim();
                if (appSoId && hSoId) return appSoId === hSoId;
                if (appSoId || hSoId) return false;
                const hTime = h.createdAt ? new Date(h.createdAt).getTime() : 0;
                return appTime > 0 && hTime > (appTime + 5000);
            });
            const isPackageRemoved = histories.some(h => {
                const hPkg = (h.packageName || '').trim().toLowerCase();
                const aPkg = (app.packageName || '').trim().toLowerCase();
                const hName = (h.appName || '').trim().toLowerCase();
                const aName = (app.appName || '').trim().toLowerCase();
                const matches = (hPkg && aPkg && hPkg === aPkg) || (hName && aName && hName === aName);
                if (!matches) return false;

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
                const hTime = h.createdAt ? new Date(h.createdAt).getTime() : 0;
                return appTime > 0 && hTime > (appTime + 5000);
            });

            const isRemoved = app.isRemoved || app.status === 'removed' || app.status === 'uninstalled' || app.proofStatus === 'removed' ||
                appHistories.some(h => h.status === 'removed' || h.stepType === 'removed' || h.status === 'uninstalled' || h.status === 'deducted' || h.stepType === 'deduction') ||
                isPackageUninstalled || isPackageRemoved;
            if (isRemoved) {
                return;
            }

            if (dupCheckEnabled) {
                const aPkgLower = String(app.packageName || '').trim().toLowerCase();
                const appSoIdTrimmed = String(app.superOfferId || '').trim();
                const hasInstallForApp = histories.some(h => {
                    if (h.stepType !== 'install') return false;
                    const hSo = String(h.superOfferId || '').trim();
                    const hPkg = String(h.packageName || '').trim().toLowerCase();
                    if (appSoIdTrimmed && hSo) return hSo === appSoIdTrimmed;
                    return Boolean(aPkgLower && hPkg === aPkgLower && !hSo);
                });
                if (!hasInstallForApp) {
                    return;
                }
                const completedSoSet = aPkgLower ? completedPackagesBySoId.get(aPkgLower) : null;
                if (completedSoSet && completedSoSet.size > 0) {
                    const hasOtherCompletedSo = Array.from(completedSoSet).some(so => so && so !== appSoIdTrimmed);
                    if (hasOtherCompletedSo) {
                        return;
                    }
                }
            }

            // Check if this task has multi-step intent/history
            const hasMultiStepHistory = Boolean(
                app.proofSubmitted ||
                app.isVerificationEnabled ||
                appHistories.some(h => h.stepType === 'screenshot' || h.stepType === 'usage' || h.stepType === 'daily_usage' || [3, 4].includes(Number(h.activeMethod)) || (h.configSnapshot && [3, 4].includes(Number(h.configSnapshot.activeMethod)))) ||
                proofs.some(p => {
                    const pSoId = (p.superOfferId || '').trim();
                    if (app.superOfferId && pSoId) return pSoId === app.superOfferId;
                    if (app.superOfferId || pSoId) return false;
                    return p.appName === app.appName || p.packageName === app.packageName || (p.offerId && p.offerId.includes(app.packageName));
                })
            );

            const isSingleStepCompleted = (
                Number(app.activeMethod) <= 2 ||
                appHistories.some(h => (Number(h.activeMethod) <= 2 || (h.configSnapshot && Number(h.configSnapshot.activeMethod) <= 2)) && h.stepType === 'install' && h.status === 'completed')
            );

            if (isSingleStepCompleted || !hasMultiStepHistory) {
                // Single-step offers (Method 1 & Method 2) are completed upon install/ad claim and must NOT be shown in pending multi-step offers
                return;
            }

            const hasExplicitSnapshot = app.configSnapshot && typeof app.configSnapshot === 'object' && Object.keys(app.configSnapshot).length > 0;
            const snapshotUsageSteps = (hasExplicitSnapshot && Array.isArray(app.configSnapshot.usageSteps) && app.configSnapshot.usageSteps.length > 0)
                ? app.configSnapshot.usageSteps
                : [];

            // Determine the actual method this specific task was started under
            // Once started as a multi-step / pending offer, it must NEVER disappear even if admin changes global activeMethod
            let taskMethod = 0;
            const hasScreenshotHistory = Boolean(
                app.proofSubmitted ||
                appHistories.some(h => h.stepType === 'screenshot' || h.activeMethod === 4 || (h.configSnapshot && Number(h.configSnapshot.activeMethod) === 4)) ||
                proofs.some(p => p.appName === app.appName || p.packageName === app.packageName || (p.offerId && p.offerId.includes(app.packageName)))
            );

            if (hasExplicitSnapshot && Number(app.configSnapshot.activeMethod) === 3) {
                taskMethod = 3;
            } else if (hasExplicitSnapshot && Number(app.configSnapshot.activeMethod) === 4) {
                taskMethod = 4;
            } else if (app.activeMethod === 3) {
                taskMethod = 3;
            } else if (app.activeMethod === 4) {
                taskMethod = 4;
            } else if (appHistories.some(h => Number(h.activeMethod) === 3 || (h.configSnapshot && Number(h.configSnapshot.activeMethod) === 3))) {
                taskMethod = 3;
            } else if (appHistories.some(h => Number(h.activeMethod) === 4 || h.stepType === 'screenshot' || (h.configSnapshot && Number(h.configSnapshot.activeMethod) === 4))) {
                taskMethod = 4;
            } else if (app.isVerificationEnabled || hasScreenshotHistory) {
                taskMethod = 4;
            } else if (hasExplicitSnapshot && snapshotUsageSteps.length > 0) {
                taskMethod = app.configSnapshot.screenshotVerificationEnabled ? 4 : 3;
            } else {
                taskMethod = (globalActiveMethod === 4) ? 4 : 3;
            }

            let configuredUsageSteps = snapshotUsageSteps.length > 0 ? snapshotUsageSteps : liveSteps;
            if (!Array.isArray(configuredUsageSteps) || configuredUsageSteps.length === 0) {
                configuredUsageSteps = [
                    { stepNumber: 1, name: 'Use App for 5 Mins', minutes: 5, usageSeconds: 300, coins: 50, status: 'pending' }
                ];
            }

            const isScreenshotOn = (taskMethod === 4);
            const baseUsageOffset = isScreenshotOn ? 3 : 2;

            const completedUsageHistories = appHistories.filter(h => {
                const isUsageType = h.stepType === 'usage' || h.stepType === 'daily_usage' ||
                    (h.stepNumber && h.stepNumber >= 1 && h.stepType !== 'install' && h.stepType !== 'screenshot' && h.stepType !== 'removed');
                const isStatusDone = (h.status === 'completed' || h.status === 'approved' || h.status === 'skipped');
                return isUsageType && isStatusDone;
            }).sort((a, b) => new Date(a.createdAt || a.completedAt || 0) - new Date(b.createdAt || b.completedAt || 0));

            const inProgressUsageHistories = appHistories.filter(h => {
                const isUsageType = h.stepType === 'usage' || h.stepType === 'daily_usage';
                return isUsageType && h.status === 'in_progress';
            });

            const hasUsageSteps = configuredUsageSteps.length > 0;
            const nowMs = Date.now();
            const enrichedUsageSteps = [];

            if (hasUsageSteps) {
                for (let idx = 0; idx < configuredUsageSteps.length; idx++) {
                    const st = configuredUsageSteps[idx] || {};
                    const expectedStepNum1 = Number(st.stepNumber) || (idx + 1);
                    const expectedStepNumOffset = idx + baseUsageOffset;

                    const thisStepHistory = completedUsageHistories.find(h => {
                        if (h.stepName && st.name && h.stepName.trim().toLowerCase() === st.name.trim().toLowerCase()) {
                            return true;
                        }
                        if (h.stepNumber === expectedStepNum1 || h.stepNumber === expectedStepNumOffset || h.stepNumber === (idx + 1)) {
                            return true;
                        }
                        return false;
                    }) || (completedUsageHistories[idx] && !completedUsageHistories[idx].stepNumber ? completedUsageHistories[idx] : null);

                    const thisStepInProgress = inProgressUsageHistories.find(h => {
                        if (h.stepName && st.name && h.stepName.trim().toLowerCase() === st.name.trim().toLowerCase()) {
                            return true;
                        }
                        return (h.stepNumber === expectedStepNum1 || h.stepNumber === expectedStepNumOffset || h.stepNumber === (idx + 1));
                    });

                    const isDone = Boolean(st.completed === true || st.isCompleted === true) || Boolean(thisStepHistory && (thisStepHistory.status === 'completed' || thisStepHistory.status === 'approved'));
                    const isSkipped = st.status === 'skipped' || Boolean(thisStepHistory && thisStepHistory.status === 'skipped');
                    const isReadyToClaim = !isDone && !isSkipped && Boolean(
                        st.readyToClaim === true ||
                        st.adminStatus === 'in_progress' ||
                        st.status === 'in_progress' ||
                        thisStepInProgress
                    );

                    const cdSec = isReadyToClaim
                        ? 0
                        : (Number(st.cooldownSeconds) || (Number(st.hoursGap) > 100 ? Number(st.hoursGap) : (Number(st.hoursGap) * 3600)) || 0);
                    let isCooldownActive = false;
                    let cooldownRemainingSeconds = 0;
                    let unlockedAtDate = null;
                    let stepStatus = 'pending';

                    if (isDone) {
                        stepStatus = 'completed';
                    } else if (isSkipped) {
                        stepStatus = 'skipped';
                    } else if (isReadyToClaim) {
                        stepStatus = 'pending';
                    } else if (idx === 0) {
                        // Step 1 is unlocked once proof is approved (or if method < 4)
                        stepStatus = 'pending';
                    } else {
                        // Step idx > 0 depends on prior step (idx - 1)
                        const prevStep = enrichedUsageSteps[idx - 1];
                        const isPriorDone = prevStep && (prevStep.completed === true || prevStep.isCompleted === true || prevStep.status === 'completed' || prevStep.status === 'skipped');

                        if (!isPriorDone) {
                            stepStatus = 'locked';
                        } else {
                            // Previous step is completed, check cooldown gap
                            const prevCompletedAt = prevStep.completedAt ? new Date(prevStep.completedAt) : new Date(app.installedAt || app.savedAt || nowMs);
                            const prevMs = (!isNaN(prevCompletedAt.getTime())) ? prevCompletedAt.getTime() : nowMs;
                            const unlockMs = prevMs + (cdSec * 1000);
                            unlockedAtDate = new Date(unlockMs);

                            if (nowMs < unlockMs) {
                                isCooldownActive = true;
                                cooldownRemainingSeconds = Math.max(0, Math.floor((unlockMs - nowMs) / 1000));
                                stepStatus = 'locked';
                            } else {
                                stepStatus = 'pending';
                            }
                        }
                    }

                    const liveStep = (Array.isArray(configuredUsageSteps) && configuredUsageSteps[idx]) || {};
                    const completedTime = thisStepHistory ? (thisStepHistory.completedAt || thisStepHistory.createdAt) : (st.completedAt || null);
                    const origUsageSec = Number(st.targetUsageSeconds) > 0
                        ? Number(st.targetUsageSeconds)
                        : (st.usageSeconds != null && Number(st.usageSeconds) > 0
                            ? Number(st.usageSeconds)
                            : (liveStep.usageSeconds != null && Number(liveStep.usageSeconds) > 0 ? Number(liveStep.usageSeconds) : ((st.minutes || 5) * 60)));

                    enrichedUsageSteps.push({
                        ...st,
                        stepNumber: expectedStepNum1,
                        name: st.name || `Use App Step ${idx + 1}`,
                        minutes: Number(st.minutes) || 5,
                        coins: Number(st.coins) || 0,
                        targetUsageSeconds: origUsageSec,
                        usageSeconds: isReadyToClaim ? 0 : origUsageSec,
                        readyToClaim: isReadyToClaim,
                        adminStatus: isDone ? 'completed' : (isReadyToClaim ? 'in_progress' : (st.adminStatus || 'pending')),
                        cooldownSeconds: cdSec,
                        hoursGap: Math.round(cdSec / 3600) || Number(st.hoursGap) || 0,
                        completed: isDone,
                        isCompleted: isDone,
                        status: stepStatus,
                        isCooldownActive: isCooldownActive,
                        cooldownActive: isCooldownActive,
                        cooldownRemainingSeconds: cooldownRemainingSeconds,
                        unlockedAt: unlockedAtDate ? unlockedAtDate.toISOString() : null,
                        cooldownExpiry: unlockedAtDate ? unlockedAtDate.getTime() : null,
                        completedAt: completedTime
                    });
                }
            }

            const allUsageStepsDone = !hasUsageSteps || enrichedUsageSteps.every(s => s.completed === true || s.status === 'skipped');

            const isScreenshotBypassed = !isScreenshotOn;
            if (isScreenshotBypassed) {
                app.proofStatus = 'approved';
                app.proofSubmitted = true;
            }
            const isScreenshotApproved = isScreenshotBypassed || app.proofStatus === 'approved' || app.status === 'approved';
            const isFullyFinished = hasUsageSteps ? (isScreenshotApproved && allUsageStepsDone) : isScreenshotApproved;
            const isRemovedOrUninstalled = app.isRemoved === true || app.status === 'removed' || app.status === 'uninstalled';

            if (!isFullyFinished && !isRemovedOrUninstalled) {
                app.activeMethod = taskMethod;
                const stepsForClient = enrichedUsageSteps.map((s, sIdx) => {
                    if (sIdx > 0 && !s.completed && s.status !== 'skipped') {
                        const prev = enrichedUsageSteps[sIdx - 1];
                        const prevDone = prev && (prev.completed === true || prev.status === 'skipped');
                        if (prevDone) {
                            if (!s.isCooldownActive) {
                                return { ...s, cooldownSeconds: 0, hoursGap: 0 };
                            }
                            return { ...s, cooldownSeconds: s.cooldownRemainingSeconds };
                        }
                    }
                    return s;
                });
                if (!app.configSnapshot || typeof app.configSnapshot !== 'object') {
                    app.configSnapshot = { ...globalSuperOfferConfig, activeMethod: taskMethod, usageSteps: stepsForClient, allUsageSteps: enrichedUsageSteps, superOfferId: app.superOfferId };
                } else {
                    app.configSnapshot = { ...app.configSnapshot, activeMethod: taskMethod, usageSteps: stepsForClient, allUsageSteps: enrichedUsageSteps, superOfferId: app.superOfferId };
                }
                app.usageSteps = stepsForClient;
                app.allUsageSteps = enrichedUsageSteps;
                pendingOffers.push(app);
            }
        });

        pendingOffers.sort((a, b) => {
            const timeA = new Date(a.installedAt || a.createdAt || a.savedAt || 0).getTime();
            const timeB = new Date(b.installedAt || b.createdAt || b.savedAt || 0).getTime();
            return timeB - timeA;
        });

        // Deduplicate pendingOffers by packageName so same app never appears twice
        const dedupedPendingOffers = [];
        const seenPendingOfferPkgs = new Set();
        for (const offer of pendingOffers) {
            const pkgKey = (offer.packageName || offer.appName || '').toLowerCase().trim();
            if (pkgKey && seenPendingOfferPkgs.has(pkgKey)) {
                continue;
            }
            if (pkgKey) seenPendingOfferPkgs.add(pkgKey);
            dedupedPendingOffers.push(offer);
        }

        console.log('🔍 [/user-pending-offers] Returning offers:', dedupedPendingOffers.map(o => ({ pkg: o.packageName, proofStatus: o.proofStatus })), 'for userId:', userId);

        return res.json({
            success: true,
            packages: dedupedPendingOffers.map(o => o.packageName),
            offers: dedupedPendingOffers,
        });
    } catch (error) {
        console.error('🔥 Error in /super-offer/user-pending-offers:', error);
        return res.status(500).json({ success: false, message: 'Internal server error' });
    }
});

// 6. CLAIM SUPER OFFER USAGE STEP (Method 3 & 4)
router.post(['/claim-usage-step', '/super-offer/claim-usage-step', '/reward/super-offer/claim-usage-step'], cryptoMiddleware, antiReplayMiddleware, verifyAuthToken, verifyAppCheck, botSpeedGuard({ minIntervalMs: 2000, maxStrikes: 3, actionLabel: 'super_offer_usage_step' }), async (req, res) => {
    let usageLockKey = '';
    try {
        let userId = req.userId;
        const { packageName, appName, stepNumber, stepName, coins, usageMinutes } = req.body || {};

        if (!userId || !packageName) {
            return res.status(400).json({ success: false, message: 'Missing userId or packageName' });
        }

        await connectMongo();
        const user = await User.findOne({
            $or: [
                { userId: String(userId).trim() },
                { email: String(userId).trim() },
                { gmail: String(userId).trim() }
            ]
        });
        if (!user) {
            return res.status(404).json({ success: false, message: 'User not found' });
        }

        const appDataDoc = await AppData.findOne({ key: 'appData' }).lean() || await AppData.findOne({}).lean();
        const superOfferConfig = appDataDoc?.config?.superOfferConfig || appDataDoc?.superOfferConfig || {};

        // Find the installed app's snapshot if available
        const reqSoIdEarly = String(req.body?.superOfferId || '').trim();
        let initialInstallHistory = null;
        if (reqSoIdEarly) {
            initialInstallHistory = await SuperOfferHistory.findOne({
                userId: { $in: [String(userId).trim(), String(user.userId || '').trim()] },
                superOfferId: reqSoIdEarly,
                stepType: 'install'
            }).sort({ createdAt: -1 }).lean();
        }
        if (!initialInstallHistory) {
            initialInstallHistory = await SuperOfferHistory.findOne({
                userId: { $in: [String(userId).trim(), String(user.userId || '').trim()] },
                packageName: String(packageName).trim(),
                stepType: 'install'
            }).sort({ createdAt: -1 }).lean();
        }

        const snapById = reqSoIdEarly ? await snapshotService.getSnapshotById(reqSoIdEarly) : null;
        const taskSnapshot = snapById || initialInstallHistory?.configSnapshot || await snapshotService.getActiveSnapshot(String(user.userId || userId).trim()) || null;
        const effectiveConfig = (taskSnapshot && typeof taskSnapshot === 'object' && (
            (Array.isArray(taskSnapshot.usageSteps) && taskSnapshot.usageSteps.length > 0) ||
            (Array.isArray(taskSnapshot.usageStepsM4) && taskSnapshot.usageStepsM4.length > 0) ||
            (Array.isArray(taskSnapshot.usageStepsM3) && taskSnapshot.usageStepsM3.length > 0)
        ))
            ? taskSnapshot
            : superOfferConfig;

        const activeMethod = Number(effectiveConfig.activeMethod) || (effectiveConfig.installTask === false ? 1 : 2);
        const isScreenshotOn = (activeMethod === 4);

        let configuredUsageSteps = [];
        if (activeMethod === 4) {
            configuredUsageSteps = (Array.isArray(effectiveConfig.usageStepsM4) && effectiveConfig.usageStepsM4.length > 0)
                ? effectiveConfig.usageStepsM4
                : (Array.isArray(effectiveConfig.usageSteps) ? effectiveConfig.usageSteps : []);
        } else if (activeMethod === 3) {
            configuredUsageSteps = (Array.isArray(effectiveConfig.usageStepsM3) && effectiveConfig.usageStepsM3.length > 0)
                ? effectiveConfig.usageStepsM3
                : (Array.isArray(effectiveConfig.usageSteps) ? effectiveConfig.usageSteps : []);
        } else {
            configuredUsageSteps = Array.isArray(effectiveConfig.usageSteps) ? effectiveConfig.usageSteps : [];
        }
        const totalUsageSteps = configuredUsageSteps.length;

        const normalizedUid = String(user?.userId || userId).trim();
        const userEmail = user?.email || user?.gmail || '';
        const uidList = [normalizedUid];
        if (user.userId) uidList.push(String(user.userId).trim());
        if (user.email) uidList.push(user.email);
        if (user.gmail) uidList.push(user.gmail);

        const reqSuperOfferId = String(req.body?.superOfferId || '').trim();
        const dupCheckEnabled = isAlreadyInstalledCheckOn(superOfferConfig);

        // 🔒 Server-Side Security: Must complete Step 1 (Install & Launch) first
        const installRecordQuery = {
            $or: [{ userId: { $in: uidList } }, { userEmail: { $in: uidList } }],
            stepType: 'install',
            $and: [
                {
                    $or: [
                        { status: { $in: ['completed', 'approved'] } },
                        { status: 'in_progress', coins: { $gt: 0 } },
                        { coins: { $gt: 0 } }
                    ]
                }
            ]
        };
        if (reqSuperOfferId) {
            installRecordQuery.superOfferId = reqSuperOfferId;
        } else {
            installRecordQuery.packageName = String(packageName).trim();
        }
        let installRecord = await SuperOfferHistory.findOne(installRecordQuery).sort({ createdAt: -1 }).lean();
        if (!installRecord && reqSuperOfferId) {
            if (dupCheckEnabled) {
                const existingOtherPkg = await SuperOfferHistory.findOne({
                    $or: [{ userId: { $in: uidList } }, { userEmail: { $in: uidList } }],
                    packageName: String(packageName).trim(),
                    superOfferId: { $ne: reqSuperOfferId, $nin: [''] },
                    status: { $in: ['completed', 'approved', 'in_progress'] }
                }).lean();
                if (existingOtherPkg) {
                    return res.status(400).json({
                        success: false,
                        alreadyInstalled: true,
                        message: 'Already installed! Please install a new app.',
                    });
                }
            }
            // Fallback to package for legacy running users
            delete installRecordQuery.superOfferId;
            installRecordQuery.packageName = String(packageName).trim();
            installRecord = await SuperOfferHistory.findOne(installRecordQuery).sort({ createdAt: -1 }).lean();
        }

        const effectiveSuperOfferId = reqSuperOfferId || installRecord?.superOfferId || '';

        const usageCountQuery = {
            userId: { $in: uidList },
            stepType: 'usage',
            status: { $in: ['completed', 'approved', 'skipped'] }
        };
        if (effectiveSuperOfferId) {
            usageCountQuery.superOfferId = effectiveSuperOfferId;
        } else {
            usageCountQuery.packageName = String(packageName).trim();
        }
        const completedUsageCountBefore = await SuperOfferHistory.countDocuments(usageCountQuery);
        let targetStepNum = Number(stepNumber) || (completedUsageCountBefore + 1);

        // Security / Robustness: Normalize stepNumber in case frontend sent overall flow index (e.g. stepNumber + 1 or + 2)
        if (configuredUsageSteps.length > 0) {
            const directMatch = configuredUsageSteps.find(s => s && Number(s.stepNumber) === targetStepNum);
            if (!directMatch) {
                const offset = isScreenshotOn ? 2 : 1;
                if (targetStepNum > offset) {
                    const deOffsetNum = targetStepNum - offset;
                    const deOffsetMatch = configuredUsageSteps.find(s => s && Number(s.stepNumber) === deOffsetNum) || configuredUsageSteps[deOffsetNum - 1];
                    if (deOffsetMatch) {
                        targetStepNum = deOffsetNum;
                    }
                }
            }
        }
        const targetStepIdx = targetStepNum - 1;

        usageLockKey = `usage:${normalizedUid}:${effectiveSuperOfferId || String(packageName).trim()}:${targetStepNum}`;
        if (inFlightSuperOfferLocks.has(usageLockKey)) {
            return res.status(429).json({
                success: false,
                message: 'Usage step claim already in progress. Please wait.'
            });
        }
        inFlightSuperOfferLocks.add(usageLockKey);

        // Double claim prevention
        const alreadyClaimedQuery = {
            userId: { $in: uidList },
            stepType: 'usage',
            $or: [
                { stepNumber: targetStepNum },
                { stepName: stepName || `Use App Step ${targetStepNum}` }
            ],
            status: { $in: ['completed', 'approved', 'skipped'] }
        };
        if (effectiveSuperOfferId) {
            alreadyClaimedQuery.superOfferId = effectiveSuperOfferId;
        } else {
            alreadyClaimedQuery.packageName = String(packageName).trim();
        }
        const alreadyClaimed = await SuperOfferHistory.findOne(alreadyClaimedQuery).lean();
        if (alreadyClaimed) {
            return res.status(200).json({
                success: true,
                alreadyClaimed: true,
                coins: 0,
                userCoins: Number(user.coins) || 0,
                message: `Step ${targetStepNum} already completed.`
            });
        }

        // Security: authoritative step coin lookup
        const matchedConfigStep = configuredUsageSteps[targetStepIdx] || configuredUsageSteps.find(s => s && s.stepNumber === targetStepNum);
        const configuredStepCoins = matchedConfigStep ? Number(matchedConfigStep.coins || matchedConfigStep.reward || 0) : 0;

        if (!installRecord) {
            return res.status(400).json({
                success: false,
                message: 'Please complete Step 1 (Install & Launch) before claiming usage steps.'
            });
        }

        // 🔒 Server-Side Security: In Method 4, Screenshot Proof MUST be approved by Admin before claiming any usage step!
        if (isScreenshotOn) {
            const proofRecord = await ScreenshotProof.findOne({
                userId: { $in: uidList },
                ...(effectiveSuperOfferId
                    ? { $or: [{ superOfferId: effectiveSuperOfferId }, { offerId: effectiveSuperOfferId }] }
                    : {
                        $or: [
                            { offerId: 'super_offer_' + String(packageName).trim() },
                            { offerId: String(packageName).trim() },
                            { packageName: String(packageName).trim() },
                            { appName: String(packageName).trim() },
                            { appName: appName || packageName }
                        ]
                    })
            }).sort({ createdAt: -1 }).lean();

            if (!proofRecord || proofRecord.status !== 'approved') {
                return res.status(400).json({
                    success: false,
                    message: 'Screenshot proof must be approved by admin before claiming usage steps.'
                });
            }
        }

        // Check if Admin explicitly placed this usage step into In Progress (ready to claim)
        const existingInProgressUsage = await SuperOfferHistory.findOne({
            userId: { $in: uidList },
            ...(effectiveSuperOfferId ? { superOfferId: effectiveSuperOfferId } : { packageName: String(packageName).trim() }),
            stepType: { $in: ['usage', 'daily_usage'] },
            status: 'in_progress',
            $or: [
                { stepNumber: targetStepNum },
                { stepName: stepName || `Use App Step ${targetStepNum}` }
            ]
        });
        const isAdminReadyToClaim = Boolean(
            existingInProgressUsage ||
            (matchedConfigStep && (
                matchedConfigStep.readyToClaim === true ||
                matchedConfigStep.adminStatus === 'in_progress' ||
                matchedConfigStep.status === 'in_progress'
            ))
        );

        // Server-Side Cooldown & Step Sequencing Enforcement (bypassed if Admin set step to In Progress / Ready to Claim)
        if (!isAdminReadyToClaim) {
            if (targetStepIdx === 0) {
                // Step 1 Usage: Verify cooldown since Install
                const installTime = installRecord.completedAt || installRecord.installedAt || installRecord.createdAt;
                const targetStepConfig = matchedConfigStep || {};
                const cdSec = (targetStepConfig.cooldownSeconds !== undefined && targetStepConfig.cooldownSeconds !== null && targetStepConfig.cooldownSeconds !== '')
                    ? Number(targetStepConfig.cooldownSeconds)
                    : ((Number(targetStepConfig.hoursGap) > 100 ? Number(targetStepConfig.hoursGap) : (Number(targetStepConfig.hoursGap) * 3600)) || 0);
                if (cdSec > 0 && installTime) {
                    const unlockTimeMs = new Date(installTime).getTime() + (cdSec * 1000);
                    const nowMs = Date.now();
                    if (nowMs < unlockTimeMs) {
                        const remainingSec = Math.ceil((unlockTimeMs - nowMs) / 1000);
                        const remainingHrs = Math.floor(remainingSec / 3600);
                        const remainingMins = Math.floor((remainingSec % 3600) / 60);
                        const remainingSecs = remainingSec % 60;
                        const timeStr = remainingHrs > 0 ? `${remainingHrs}h ${remainingMins}m` : (remainingMins > 0 ? `${remainingMins}m ${remainingSecs}s` : `${remainingSecs}s`);
                        return res.status(400).json({
                            success: false,
                            message: `Step ${targetStepNum} is in cooldown. Please wait ${timeStr} before claiming.`
                        });
                    }
                }
            } else if (targetStepIdx > 0) {
                const prevStepNum = targetStepIdx; // e.g. 1 for step 2
                const prevStepInSnapDone = Boolean(
                    configuredUsageSteps[targetStepIdx - 1] && (
                        configuredUsageSteps[targetStepIdx - 1].completed === true ||
                        configuredUsageSteps[targetStepIdx - 1].isCompleted === true ||
                        configuredUsageSteps[targetStepIdx - 1].status === 'completed' ||
                        configuredUsageSteps[targetStepIdx - 1].status === 'skipped'
                    )
                );
                const prevStepHistory = await SuperOfferHistory.findOne({
                    userId: { $in: uidList },
                    ...(effectiveSuperOfferId ? { superOfferId: effectiveSuperOfferId } : { packageName: String(packageName).trim() }),
                    stepType: 'usage',
                    $or: [
                        { stepNumber: prevStepNum },
                        { stepName: (configuredUsageSteps[targetStepIdx - 1]?.name) }
                    ],
                    status: { $in: ['completed', 'approved', 'skipped'] }
                }).sort({ createdAt: -1 }).lean();

                if (!prevStepHistory && !prevStepInSnapDone) {
                    return res.status(400).json({
                        success: false,
                        message: `Please complete Step ${prevStepNum} before claiming Step ${targetStepNum}.`
                    });
                }

                const prevCompletedAt = prevStepHistory
                    ? (prevStepHistory.completedAt || prevStepHistory.createdAt)
                    : (configuredUsageSteps[targetStepIdx - 1]?.completedAt || null);
                const targetStepConfig = matchedConfigStep || {};
                const cdSec = (targetStepConfig.cooldownSeconds !== undefined && targetStepConfig.cooldownSeconds !== null && targetStepConfig.cooldownSeconds !== '')
                    ? Number(targetStepConfig.cooldownSeconds)
                    : ((Number(targetStepConfig.hoursGap) > 100 ? Number(targetStepConfig.hoursGap) : (Number(targetStepConfig.hoursGap) * 3600)) || 0);
                if (prevCompletedAt && cdSec > 0) {
                    const unlockTimeMs = new Date(prevCompletedAt).getTime() + (cdSec * 1000);
                    const nowMs = Date.now();

                    if (nowMs < unlockTimeMs) {
                        const remainingSec = Math.ceil((unlockTimeMs - nowMs) / 1000);
                        const remainingHrs = Math.floor(remainingSec / 3600);
                        const remainingMins = Math.floor((remainingSec % 3600) / 60);
                        const remainingSecs = remainingSec % 60;
                        const timeStr = remainingHrs > 0 ? `${remainingHrs}h ${remainingMins}m` : (remainingMins > 0 ? `${remainingMins}m ${remainingSecs}s` : `${remainingSecs}s`);
                        return res.status(400).json({
                            success: false,
                            message: `Step ${targetStepNum} is in cooldown. Please wait ${timeStr} before claiming.`
                        });
                    }
                }
            }
        }

        const stepStatus = req.body?.status === 'skipped' ? 'skipped' : 'completed';
        const coinsToAdd = stepStatus === 'skipped' ? 0 : (configuredStepCoins > 0 ? configuredStepCoins : Number(coins) || 0);

        const finalProvider = 'Super Offer Usage';

        // Update each step in usageSteps with explicit true/false
        const updatedUsageSteps = configuredUsageSteps.map((st, idx) => {
            const isTarget = (Number(st.stepNumber) === targetStepNum) || (idx === targetStepIdx);
            const wasDone = Boolean(st.completed === true || st.isCompleted === true);
            const realUsageSec = Number(st.targetUsageSeconds) > 0 ? Number(st.targetUsageSeconds) : st.usageSeconds;
            if (isTarget) {
                return {
                    ...st,
                    stepNumber: Number(st.stepNumber) || (idx + 1),
                    usageSeconds: realUsageSec,
                    readyToClaim: false,
                    adminStatus: stepStatus,
                    completed: true,
                    isCompleted: true,
                    status: stepStatus,
                    completedAt: new Date()
                };
            }
            return {
                ...st,
                stepNumber: Number(st.stepNumber) || (idx + 1),
                completed: wasDone,
                isCompleted: wasDone,
                status: st.status || (wasDone ? 'completed' : 'pending'),
                completedAt: st.completedAt || null
            };
        });

        const isAllUsageDone = updatedUsageSteps.length > 0 && updatedUsageSteps.every(s => s.completed === true || s.status === 'skipped');
        const isFinalStep = isAllUsageDone || (completedUsageCountBefore + 1) >= totalUsageSteps;

        const updatedSnapshot = {
            ...(effectiveConfig && typeof effectiveConfig === 'object' ? effectiveConfig : {}),
            superOfferId: effectiveSuperOfferId || effectiveConfig?.superOfferId || '',
            usageSteps: updatedUsageSteps
        };
        if (activeMethod === 4 && Array.isArray(updatedSnapshot.usageStepsM4)) {
            updatedSnapshot.usageStepsM4 = updatedUsageSteps;
        }
        if (activeMethod === 3 && Array.isArray(updatedSnapshot.usageStepsM3)) {
            updatedSnapshot.usageStepsM3 = updatedUsageSteps;
        }
        if (Array.isArray(updatedSnapshot.allUsageSteps)) {
            updatedSnapshot.allUsageSteps = updatedUsageSteps;
        }

        const now = new Date();
        const istOffset = 5.5 * 60 * 60 * 1000;
        const istNow = new Date(now.getTime() + istOffset);
        const todayIstDateStr = istNow.toISOString().split('T')[0];

        const atomicUserInc = {};
        if (coinsToAdd > 0) {
            atomicUserInc.coins = coinsToAdd;
            atomicUserInc.totalCoins = coinsToAdd;
        }
        const atomicUserSet = { lastActiveAt: now };

        if (isFinalStep) {
            await snapshotService.saveSnapshot({ superOfferId: updatedSnapshot.superOfferId, userId: user.userId, snapshot: updatedSnapshot, status: 'completed', forceStatus: true }).catch(() => { });
            atomicUserSet.isSuperOfferUnlocked = false;
            atomicUserSet.superOfferUnlockedAt = null;
            atomicUserSet.lastSuperOfferClaim = now;
            atomicUserSet.superOfferAssignedDateStr = todayIstDateStr;
            atomicUserInc.superOfferClaimsToday = 1;
            atomicUserInc.completedSuperOffers = 1;

            // Track Daily Challenge progress for Super Offer All Steps
            try {
                const { trackDailyChallengeProgress } = require('./dailyChallengeApiRoutes');
                trackDailyChallengeProgress(normalizedUid, 'super_offer_all_steps', 1);
                trackDailyChallengeProgress(normalizedUid, 'super_offer', 1);
            } catch (dcErr) {
                console.error('⚠️ Error tracking daily challenge for super_offer_all_steps:', dcErr);
            }
        } else {
            await snapshotService.saveSnapshot({ superOfferId: updatedSnapshot.superOfferId, userId: user.userId, snapshot: updatedSnapshot }).catch(() => { });
        }

        const updatedUser = await User.findOneAndUpdate(
            { _id: user._id },
            {
                $set: atomicUserSet,
                ...(Object.keys(atomicUserInc).length > 0 ? { $inc: atomicUserInc } : {})
            },
            { new: true }
        );
        if (updatedUser) {
            user.coins = updatedUser.coins;
        }

        if (coinsToAdd > 0) {
            const superOfferOrderId = 'SOU_' + Date.now() + '_' + Math.random().toString(36).substring(2, 7);
            const offerAppName = String(appName || packageName || 'Super Offer App').trim();

            await RewardHistory.create({
                appName: offerAppName,
                userId: normalizedUid,
                provider: isFinalStep ? 'Super Offer' : finalProvider,
                coins: coinsToAdd,
                gems: 0,
                rewardType: 'coin',
                orderId: superOfferOrderId,
                offerId: effectiveSuperOfferId || String(packageName).trim(),
                superOfferId: effectiveSuperOfferId || null,
                timestamp: now,
                createdAt: now,
            });
        }

        if (existingInProgressUsage) {
            existingInProgressUsage.superOfferId = effectiveSuperOfferId;
            existingInProgressUsage.stepNumber = targetStepNum;
            existingInProgressUsage.stepName = stepName || `Use App Step ${targetStepNum}`;
            existingInProgressUsage.stepType = 'usage';
            existingInProgressUsage.status = stepStatus;
            existingInProgressUsage.coins = coinsToAdd;
            existingInProgressUsage.usageMinutes = Number(usageMinutes) || 0;
            existingInProgressUsage.isVerificationEnabled = isScreenshotOn;
            existingInProgressUsage.configSnapshot = updatedSnapshot;
            existingInProgressUsage.completedAt = new Date();
            await existingInProgressUsage.save();
        } else {
            await SuperOfferHistory.create({
                userId: normalizedUid,
                userEmail,
                superOfferId: effectiveSuperOfferId,
                packageName: String(packageName).trim(),
                appName: appName || packageName,
                activeMethod: activeMethod,
                stepNumber: targetStepNum,
                stepName: stepName || `Use App Step ${targetStepNum}`,
                stepType: 'usage',
                status: stepStatus,
                coins: coinsToAdd,
                usageMinutes: Number(usageMinutes) || 0,
                isVerificationEnabled: isScreenshotOn,
                configSnapshot: updatedSnapshot,
                completedAt: new Date(),
                createdAt: new Date(),
            });
        }

        await SuperOfferHistory.updateMany(
            {
                userId: { $in: uidList },
                ...(effectiveSuperOfferId ? { superOfferId: effectiveSuperOfferId } : { packageName: String(packageName).trim() })
            },
            {
                $set: { configSnapshot: updatedSnapshot }
            }
        ).catch(e => console.error('Error updating history configSnapshot:', e));

        // For Method 4: verify proof is approved before marking install step as completed
        let proofApproved = true;
        if (isScreenshotOn) {
            const proofRecord = await ScreenshotProof.findOne({
                userId: { $in: uidList },
                $or: [
                    ...(effectiveSuperOfferId ? [{ superOfferId: effectiveSuperOfferId }, { offerId: effectiveSuperOfferId }] : []),
                    { offerId: 'super_offer_' + String(packageName).trim() },
                    { offerId: String(packageName).trim() },
                    { packageName: String(packageName).trim() },
                    { appName: String(packageName).trim() },
                    { appName: appName || packageName }
                ]
            }).lean();
            proofApproved = proofRecord ? proofRecord.status === 'approved' : false;
        }

        if (isFinalStep && (!isScreenshotOn || proofApproved)) {
            await SuperOfferHistory.updateMany(
                {
                    userId: { $in: uidList },
                    ...(effectiveSuperOfferId ? { superOfferId: effectiveSuperOfferId } : { packageName: String(packageName).trim() }),
                    stepType: 'install'
                },
                {
                    $set: { status: 'completed', completedAt: new Date() }
                }
            );
        }

        return res.json({
            success: true,
            coins: user.coins,
            superOfferId: effectiveSuperOfferId,
            message: `+${coinsToAdd} coins credited!`,
        });
    } catch (error) {
        console.error('🔥 Error in claim-usage-step:', error);
        return res.status(500).json({ success: false, message: 'Internal server error' });
    } finally {
        if (usageLockKey) inFlightSuperOfferLocks.delete(usageLockKey);
    }
});

// 6.1 SKIP SUPER OFFER USAGE STEP (Method 3 & 4)
router.post(['/skip-usage-step', '/super-offer/skip-usage-step', '/reward/super-offer/skip-usage-step'], cryptoMiddleware, antiReplayMiddleware, verifyAuthToken, async (req, res) => {
    try {
        let userId = req.body?.userId || req.headers['user-id'] || req.headers['x-user-id'] || req.query?.userId;
        const { packageName, appName, stepNumber, stepName } = req.body || {};

        if (!userId || !packageName) {
            return res.status(400).json({ success: false, message: 'Missing userId or packageName' });
        }

        await connectMongo();
        const user = await User.findOne({
            $or: [
                { userId: String(userId).trim() },
                { email: String(userId).trim() },
                { gmail: String(userId).trim() }
            ]
        });
        if (!user) {
            return res.status(404).json({ success: false, message: 'User not found' });
        }

        const appDataDoc = await AppData.findOne({ key: 'appData' }).lean() || await AppData.findOne({}).lean();
        const superOfferConfig = appDataDoc?.config?.superOfferConfig || appDataDoc?.superOfferConfig || {};

        const initialInstallHistory = await SuperOfferHistory.findOne({
            userId: { $in: [String(userId).trim(), String(user.userId || '').trim()] },
            packageName: String(packageName).trim(),
            stepType: 'install'
        }).sort({ createdAt: -1 }).lean();

        const taskSnapshot = initialInstallHistory?.configSnapshot || await snapshotService.getActiveSnapshot(String(user.userId || userId).trim()) || null;
        const effectiveConfig = (taskSnapshot && typeof taskSnapshot === 'object' && Array.isArray(taskSnapshot.usageSteps) && taskSnapshot.usageSteps.length > 0)
            ? taskSnapshot
            : superOfferConfig;

        const activeMethod = Number(effectiveConfig.activeMethod) || (effectiveConfig.installTask === false ? 1 : 2);
        const isScreenshotOn = (activeMethod === 4);

        let configuredUsageSteps = [];
        if (activeMethod === 4) {
            configuredUsageSteps = (Array.isArray(effectiveConfig.usageStepsM4) && effectiveConfig.usageStepsM4.length > 0)
                ? effectiveConfig.usageStepsM4
                : (Array.isArray(effectiveConfig.usageSteps) ? effectiveConfig.usageSteps : []);
        } else if (activeMethod === 3) {
            configuredUsageSteps = (Array.isArray(effectiveConfig.usageStepsM3) && effectiveConfig.usageStepsM3.length > 0)
                ? effectiveConfig.usageStepsM3
                : (Array.isArray(effectiveConfig.usageSteps) ? effectiveConfig.usageSteps : []);
        } else {
            configuredUsageSteps = Array.isArray(effectiveConfig.usageSteps) ? effectiveConfig.usageSteps : [];
        }
        const totalUsageSteps = configuredUsageSteps.length;

        const normalizedUid = String(user?.userId || userId).trim();
        const userEmail = user?.email || user?.gmail || '';
        const uidList = [normalizedUid];
        if (user.userId) uidList.push(String(user.userId).trim());
        if (user.email) uidList.push(user.email);
        if (user.gmail) uidList.push(user.gmail);

        const reqSuperOfferId = String(req.body?.superOfferId || '').trim();

        const usageCountQuery = {
            userId: { $in: uidList },
            stepType: 'usage',
            status: { $in: ['completed', 'approved', 'skipped'] }
        };
        if (reqSuperOfferId) {
            usageCountQuery.superOfferId = reqSuperOfferId;
        } else {
            usageCountQuery.packageName = String(packageName).trim();
        }

        const completedUsageCountBefore = await SuperOfferHistory.countDocuments(usageCountQuery);
        let targetStepNum = Number(stepNumber) || (completedUsageCountBefore + 1);

        // Security / Robustness: Normalize stepNumber in case frontend sent overall flow index (e.g. stepNumber + 1 or + 2)
        if (configuredUsageSteps.length > 0) {
            const directMatch = configuredUsageSteps.find(s => s && Number(s.stepNumber) === targetStepNum);
            if (!directMatch) {
                const offset = isScreenshotOn ? 2 : 1;
                if (targetStepNum > offset) {
                    const deOffsetNum = targetStepNum - offset;
                    const deOffsetMatch = configuredUsageSteps.find(s => s && Number(s.stepNumber) === deOffsetNum) || configuredUsageSteps[deOffsetNum - 1];
                    if (deOffsetMatch) {
                        targetStepNum = deOffsetNum;
                    }
                }
            }
        }
        const targetStepIdx = targetStepNum - 1;

        // Double skip/claim prevention
        const alreadyDoneQuery = {
            userId: { $in: uidList },
            stepType: 'usage',
            $or: [
                { stepNumber: targetStepNum },
                { stepName: stepName || `Use App Step ${targetStepNum}` }
            ],
            status: { $in: ['completed', 'approved', 'skipped'] }
        };
        if (reqSuperOfferId) {
            alreadyDoneQuery.superOfferId = reqSuperOfferId;
        } else {
            alreadyDoneQuery.packageName = String(packageName).trim();
        }

        const alreadyDone = await SuperOfferHistory.findOne(alreadyDoneQuery).lean();
        if (alreadyDone) {
            return res.status(400).json({
                success: false,
                message: `Step ${targetStepNum} has already been processed.`
            });
        }

        // Prior step completion check
        if (targetStepIdx > 0) {
            const prevStepNum = targetStepIdx;
            const prevStepHistory = await SuperOfferHistory.findOne({
                userId: { $in: uidList },
                ...(reqSuperOfferId ? { superOfferId: reqSuperOfferId } : { packageName: String(packageName).trim() }),
                stepType: 'usage',
                $or: [
                    { stepNumber: prevStepNum },
                    { stepName: (configuredUsageSteps[targetStepIdx - 1]?.name) }
                ],
                status: { $in: ['completed', 'approved', 'skipped'] }
            }).sort({ createdAt: -1 }).lean();

            if (!prevStepHistory) {
                return res.status(400).json({
                    success: false,
                    message: `Please complete Step ${prevStepNum} before skipping Step ${targetStepNum}.`
                });
            }
        }

        const updatedUsageSteps = configuredUsageSteps.map((st, idx) => {
            const isTarget = (Number(st.stepNumber) === targetStepNum) || (idx === targetStepIdx);
            const wasDone = Boolean(st.completed === true || st.isCompleted === true);
            if (isTarget) {
                return {
                    ...st,
                    stepNumber: Number(st.stepNumber) || (idx + 1),
                    completed: true,
                    isCompleted: true,
                    status: 'skipped',
                    completedAt: new Date()
                };
            }
            return {
                ...st,
                stepNumber: Number(st.stepNumber) || (idx + 1),
                completed: wasDone,
                isCompleted: wasDone,
                status: st.status || (wasDone ? 'completed' : 'pending'),
                completedAt: st.completedAt || null
            };
        });

        const isAllUsageDone = updatedUsageSteps.length > 0 && updatedUsageSteps.every(s => s.completed === true || s.status === 'skipped');
        const isFinalStep = isAllUsageDone || (completedUsageCountBefore + 1) >= totalUsageSteps;

        const updatedSnapshot = {
            ...(effectiveConfig && typeof effectiveConfig === 'object' ? effectiveConfig : {}),
            superOfferId: reqSuperOfferId || effectiveConfig?.superOfferId || '',
            usageSteps: updatedUsageSteps
        };

        const now = new Date();
        const istOffset = 5.5 * 60 * 60 * 1000;
        const istNow = new Date(now.getTime() + istOffset);
        const todayIstDateStr = istNow.toISOString().split('T')[0];

        if (isFinalStep) {
            user.isSuperOfferUnlocked = false;
            user.superOfferUnlockedAt = null;
            await snapshotService.saveSnapshot({ superOfferId: updatedSnapshot.superOfferId, userId: user.userId, snapshot: updatedSnapshot, status: 'completed', forceStatus: true }).catch(() => { });
            user.lastSuperOfferClaim = now;
            user.superOfferClaimsToday = (Number(user.superOfferClaimsToday) || 0) + 1;
            user.completedSuperOffers = (Number(user.completedSuperOffers) || 0) + 1;
            user.superOfferAssignedDateStr = todayIstDateStr;

            // Track Daily Challenge progress for Super Offer All Steps
            try {
                const { trackDailyChallengeProgress } = require('./dailyChallengeApiRoutes');
                trackDailyChallengeProgress(normalizedUid, 'super_offer_all_steps', 1);
                trackDailyChallengeProgress(normalizedUid, 'super_offer', 1);
            } catch (dcErr) {
                console.error('⚠️ Error tracking daily challenge for super_offer_all_steps:', dcErr);
            }
        } else {
            await snapshotService.saveSnapshot({ superOfferId: updatedSnapshot.superOfferId, userId: user.userId, snapshot: updatedSnapshot }).catch(() => { });
        }
        user.lastActiveAt = now;
        await user.save();

        await SuperOfferHistory.create({
            userId: normalizedUid,
            userEmail,
            superOfferId: reqSuperOfferId || '',
            packageName: String(packageName).trim(),
            appName: String(appName || packageName).trim(),
            activeMethod: activeMethod,
            stepNumber: targetStepNum,
            stepName: stepName || `Use App Step ${targetStepNum}`,
            stepType: 'usage',
            status: 'skipped',
            coins: 0,
            usageMinutes: 0,
            isVerificationEnabled: isScreenshotOn,
            configSnapshot: updatedSnapshot,
            completedAt: new Date(),
            createdAt: new Date(),
        });

        await SuperOfferHistory.updateMany(
            {
                userId: { $in: uidList },
                ...(reqSuperOfferId ? { superOfferId: reqSuperOfferId } : { packageName: String(packageName).trim() })
            },
            {
                $set: { configSnapshot: updatedSnapshot }
            }
        ).catch(e => console.error('Error updating history configSnapshot in skip:', e));

        // For Method 4: verify proof is approved before marking install step as completed
        let skipProofApproved = true;
        if (isScreenshotOn) {
            const skipProofRecord = await ScreenshotProof.findOne({
                userId: { $in: uidList },
                $or: [
                    ...(reqSuperOfferId ? [{ superOfferId: reqSuperOfferId }, { offerId: reqSuperOfferId }] : []),
                    { offerId: 'super_offer_' + String(packageName).trim() },
                    { offerId: String(packageName).trim() },
                    { packageName: String(packageName).trim() },
                    { appName: String(packageName).trim() },
                    { appName: appName || packageName }
                ]
            }).lean();
            skipProofApproved = skipProofRecord ? skipProofRecord.status === 'approved' : false;
        }

        if (isFinalStep && (!isScreenshotOn || skipProofApproved)) {
            await SuperOfferHistory.updateMany(
                {
                    userId: { $in: uidList },
                    ...(reqSuperOfferId ? { superOfferId: reqSuperOfferId } : { packageName: String(packageName).trim() }),
                    stepType: 'install'
                },
                {
                    $set: { status: 'completed', completedAt: new Date() }
                }
            );
        }

        return res.json({
            success: true,
            coins: user.coins,
            superOfferId: reqSuperOfferId,
            message: 'Step skipped successfully',
        });
    } catch (error) {
        console.error('🔥 Error in skip-usage-step:', error);
        return res.status(500).json({ success: false, message: 'Internal server error' });
    }
});

// 6.2 REMOVE SUPER OFFER
router.post(['/remove-offer', '/super-offer/remove-offer', '/reward/super-offer/remove-offer'], cryptoMiddleware, antiReplayMiddleware, verifyAuthToken, async (req, res) => {
    try {
        let userId = req.body?.userId || req.headers['user-id'] || req.headers['x-user-id'] || req.query?.userId;
        const { packageName, appName, reason, eventType } = req.body || {};

        if (!userId || !packageName) {
            return res.status(400).json({ success: false, message: 'Missing userId or packageName' });
        }

        await connectMongo();
        const mongoose = require('mongoose');
        const userOrQueries = [
            { userId: String(userId).trim() },
            { email: String(userId).trim() },
            { gmail: String(userId).trim() }
        ];
        if (mongoose.Types.ObjectId.isValid(String(userId).trim())) {
            userOrQueries.push({ _id: new mongoose.Types.ObjectId(String(userId).trim()) });
        }
        const user = await User.findOne({ $or: userOrQueries });
        if (!user) {
            return res.status(404).json({ success: false, message: 'User not found' });
        }

        const normalizedUid = String(user.userId || userId).trim();
        const userEmail = user.email || user.gmail || '';
        const uidList = [normalizedUid];
        if (user.userId) uidList.push(String(user.userId).trim());
        if (user.email) uidList.push(user.email);
        if (user.gmail) uidList.push(user.gmail);
        const pkgTrimmed = String(packageName).trim();
        const appNameTrimmed = String(appName || packageName).trim();

        const superOfferId = String(req.body?.superOfferId || '').trim();
        const isUninstalled = eventType === 'uninstalled' || reason === 'uninstalled' || req.body?.isUninstalled === true || req.body?.status === 'uninstalled';
        const actionType = isUninstalled ? 'uninstalled' : 'removed';
        const actionName = isUninstalled ? 'Offer Uninstalled' : 'Offer Removed';

        // 1. Perform Coin Deduction first (if enableRemovalDeduction is ON)
        try {
            await handleOfferRemovalDeduction(user, pkgTrimmed, appNameTrimmed, actionType, superOfferId);
        } catch (dedErr) {
            console.error('⚠️ Error during offer removal deduction:', dedErr);
        }

        // 2. Mark SuperOfferHistory records as actionType (mark all records for this specific session)
        const histUpdateFilter = {
            $or: [{ userId: { $in: uidList } }, { userEmail: { $in: uidList } }]
        };
        if (superOfferId) {
            histUpdateFilter.superOfferId = superOfferId;
        } else {
            histUpdateFilter.packageName = pkgTrimmed;
            histUpdateFilter.stepType = { $ne: 'install' };
        }

        await SuperOfferHistory.updateMany(
            histUpdateFilter,
            {
                $set: { status: actionType }
            }
        );

        // 3. Insert Event in SuperOfferHistory only if deduction record wasn't created
        const existingDeductionRecord = await SuperOfferHistory.findOne({
            $or: [{ userId: { $in: uidList } }, { userEmail: { $in: uidList } }],
            packageName: pkgTrimmed,
            stepType: 'deduction',
            ...(superOfferId ? { superOfferId } : {})
        });
        if (!existingDeductionRecord) {
            await SuperOfferHistory.create({
                userId: normalizedUid,
                userEmail,
                superOfferId: superOfferId || '',
                packageName: pkgTrimmed,
                appName: appNameTrimmed,
                stepNumber: 0,
                stepName: actionName,
                stepType: actionType,
                status: actionType,
                coins: 0,
                usageMinutes: 0,
                isVerificationEnabled: true,
                completedAt: new Date(),
                createdAt: new Date(),
            });
        }

        // 4. Mark all matching ScreenshotProof records as actionType
        const proofQueryConditions = [
            { offerId: `super_offer_${pkgTrimmed}` },
            { offerId: pkgTrimmed },
            { packageName: pkgTrimmed },
            { appName: pkgTrimmed },
            { appName: appNameTrimmed }
        ];
        if (superOfferId) {
            proofQueryConditions.push({ superOfferId: superOfferId });
        }

        await ScreenshotProof.updateMany(
            {
                $and: [
                    { $or: [{ userId: { $in: uidList } }, { userEmail: { $in: uidList } }] },
                    { $or: proofQueryConditions }
                ]
            },
            {
                $set: {
                    status: actionType,
                    rejectionReason: `Offer ${actionType} by user`,
                    reviewedAt: new Date(),
                    reviewedBy: 'user'
                }
            }
        );

        // 5. Update Snapshot status to prevent reuse
        if (superOfferId) {
            await snapshotService.saveSnapshot({
                superOfferId: superOfferId,
                status: actionType,
                forceStatus: true
            }).catch(() => { });
        }

        // 6. Reset user unlock state and snapshot on removal
        await User.updateMany(
            { $or: [{ userId: { $in: uidList } }, { email: { $in: uidList } }, { gmail: { $in: uidList } }] },
            { $set: { isSuperOfferUnlocked: false, superOfferUnlockedAt: null } }
        ).catch(() => { });
        await snapshotService.setActiveSnapshot(normalizedUid, null, actionType).catch(() => { });

        return res.json({
            success: true,
            message: 'Offer removed successfully'
        });
    } catch (error) {
        console.error('🔥 Error in remove-offer:', error);
        return res.status(500).json({ success: false, message: 'Internal server error' });
    }
});

// 7. LOG SUPER OFFER ACTIVITY
router.post(['/log-activity', '/super-offer/log-activity', '/reward/super-offer/log-activity'], cryptoMiddleware, verifyAuthToken, async (req, res) => {
    try {
        let userId = req.body?.userId || req.headers['user-id'] || req.headers['x-user-id'] || req.query?.userId;
        const { packageName, appName, stepNumber, stepName, stepType, status, coins, usageMinutes, proofImageUrl, rejectionReason } = req.body || {};

        if (!userId || !packageName) {
            return res.status(400).json({ success: false, message: 'Missing userId or packageName' });
        }

        await connectMongo();

        const user = await User.findOne({
            $or: [
                { userId: String(userId).trim() },
                { email: String(userId).trim() },
                { gmail: String(userId).trim() }
            ]
        });

        const userEmail = user?.email || user?.gmail || '';
        const normalizedUid = String(user?.userId || userId).trim();

        const userActiveSnap = await snapshotService.getActiveSnapshot(normalizedUid);

        const activeMethod = req.body?.activeMethod !== undefined
            ? Number(req.body.activeMethod)
            : (userActiveSnap?.activeMethod ? Number(userActiveSnap.activeMethod) : 2);

        const isVerif = req.body?.isVerificationEnabled !== undefined
            ? Boolean(req.body.isVerificationEnabled)
            : (activeMethod === 3 || activeMethod === 4 || stepType === 'usage' || stepType === 'screenshot');

        let snapshot = req.body?.configSnapshot || userActiveSnap || null;
        if (snapshot && typeof snapshot === 'object') {
            snapshot = { ...snapshot, activeMethod: activeMethod };
            if (Array.isArray(snapshot.usageSteps)) {
                snapshot.usageSteps = snapshot.usageSteps.map((st, idx) => ({
                    ...st,
                    stepNumber: Number(st.stepNumber) || (idx + 1),
                    completed: Boolean(st.completed === true || st.isCompleted === true),
                    isCompleted: Boolean(st.completed === true || st.isCompleted === true),
                    status: st.status || ((st.completed === true || st.isCompleted === true) ? 'completed' : 'pending'),
                }));
            }
        } else if (activeMethod === 3 || activeMethod === 4) {
            snapshot = { activeMethod: activeMethod };
        }

        const superOfferId = String(req.body?.superOfferId || snapshot?.superOfferId || '').trim();

        // 🔍 Deduplicate Install Activity: prevent duplicate entries when /claim & /log-activity run together
        const isInstallStep = (stepType === 'install') && (Number(stepNumber) === 1 || !stepNumber);
        let existingRecord = null;

        if (isInstallStep) {
            const recentWindow = { createdAt: { $gte: new Date(Date.now() - 15 * 60 * 1000) } };
            const noRealSoId = { $or: [{ superOfferId: { $in: ['', null] } }, { superOfferId: { $exists: false } }, { superOfferId: /^so_/ }] };
            // Only merge into SAME offer session, or a recent record that has no real superOfferId yet
            const queryConditions = superOfferId
                ? [{ superOfferId: superOfferId }, { $and: [recentWindow, noRealSoId] }]
                : [recentWindow];
            existingRecord = await SuperOfferHistory.findOne({
                userId: normalizedUid,
                packageName,
                stepType: 'install',
                $or: queryConditions
            }).sort({ createdAt: -1 });
        }

        if (existingRecord) {
            if (superOfferId) existingRecord.superOfferId = superOfferId;
            if (appName && (!existingRecord.appName || existingRecord.appName === packageName)) existingRecord.appName = appName;
            if (activeMethod) existingRecord.activeMethod = activeMethod;
            if (status && !(existingRecord.status === 'completed' && status === 'in_progress')) existingRecord.status = status;
            if (Number(coins) > 0) existingRecord.coins = Number(coins);
            if (Number(usageMinutes) > 0) existingRecord.usageMinutes = Number(usageMinutes);
            if (proofImageUrl) existingRecord.proofImageUrl = proofImageUrl;
            if (rejectionReason) existingRecord.rejectionReason = rejectionReason;
            if (snapshot) existingRecord.configSnapshot = snapshot;
            if (req.body?.installedAt) existingRecord.installedAt = new Date(Number(req.body.installedAt) || req.body.installedAt);
            if (status === 'completed' && !existingRecord.completedAt) existingRecord.completedAt = new Date();
            await existingRecord.save();
        } else {
            await SuperOfferHistory.create({
                userId: normalizedUid,
                userEmail,
                superOfferId: superOfferId || '',
                packageName,
                appName: appName || packageName,
                activeMethod: activeMethod,
                stepNumber: Number(stepNumber) || 1,
                stepName: stepName || 'Install App',
                stepType: stepType || 'install',
                status: status || 'in_progress',
                coins: Number(coins) || 0,
                usageMinutes: Number(usageMinutes) || 0,
                proofImageUrl: proofImageUrl || '',
                rejectionReason: rejectionReason || '',
                isVerificationEnabled: isVerif,
                configSnapshot: snapshot,
                installedAt: req.body?.installedAt ? new Date(Number(req.body.installedAt) || req.body.installedAt) : new Date(),
                completedAt: (status === 'completed') ? new Date() : null,
                createdAt: new Date(),
            });
        }

        // If activity logged is uninstalled or removed, handle deduction if enabled
        if (stepType === 'uninstalled' || stepType === 'removed' || status === 'uninstalled' || status === 'removed') {
            const actionType = (stepType === 'uninstalled' || status === 'uninstalled') ? 'uninstalled' : 'removed';
            await handleOfferRemovalDeduction(user, packageName, appName, actionType, superOfferId);

            // Also mark any ScreenshotProof and SuperOfferHistory records as actionType so they don't linger in admin review
            const uidList = [normalizedUid];
            if (user?.userId) uidList.push(String(user.userId).trim());
            if (user?.email) uidList.push(user.email);
            if (user?.gmail) uidList.push(user.gmail);

            await SuperOfferHistory.updateMany(
                {
                    $or: [{ userId: { $in: uidList } }, { userEmail: { $in: uidList } }],
                    packageName: packageName
                },
                {
                    $set: { status: actionType }
                }
            ).catch(e => console.error('Error updating SuperOfferHistory on log-activity uninstall:', e));

            await ScreenshotProof.updateMany(
                {
                    $and: [
                        { $or: [{ userId: { $in: uidList } }, { userEmail: { $in: uidList } }] },
                        {
                            $or: [
                                { offerId: `super_offer_${packageName}` },
                                { offerId: packageName },
                                { packageName: packageName },
                                { appName: packageName },
                                { appName: appName }
                            ]
                        }
                    ]
                },
                {
                    $set: { status: actionType }
                }
            ).catch(e => console.error('Error updating ScreenshotProof on log-activity uninstall:', e));

            // Reset user unlock state and snapshot on removal/uninstallation!
            await User.updateMany(
                { $or: [{ userId: { $in: uidList } }, { email: { $in: uidList } }, { gmail: { $in: uidList } }] },
                { $set: { isSuperOfferUnlocked: false, superOfferUnlockedAt: null } }
            ).catch(e => console.error('Error updating User unlock state on log-activity removal:', e));
            await snapshotService.setActiveSnapshot(normalizedUid, null, actionType).catch(() => { });
        }

        // If install step activity is logged, update latest Super Offer Unlock record with this appName
        if ((stepType === 'install' || Number(stepNumber) === 1) && appName && !['gamedost', 'game dost'].includes(String(appName).toLowerCase())) {
            const latestUnlock = await RewardHistory.findOne({
                userId: normalizedUid,
                provider: 'Super Offer Unlock',
                appName: { $in: ['gamedost', 'game dost', 'Super Offer', null, ''] }
            }).sort({ createdAt: -1 });
            if (latestUnlock) {
                latestUnlock.appName = appName;
                await latestUnlock.save().catch(e => console.error('Error updating unlock record appName in log-activity:', e));
            }
        }

        return res.json({ success: true });
    } catch (error) {
        console.error('🔥 Error in /super-offer/log-activity:', error);
        return res.status(500).json({ success: false, message: 'Internal server error' });
    }
});

// 8. CLAIM SUPER OFFER (Method 1 & Method 2 direct finish)
router.post(['/', '/reward/super-offer', '/claim-super-offer', '/claim', '/super-offer/claim', '/super-offer'], cryptoMiddleware, antiReplayMiddleware, verifyAuthToken, verifyAppCheck, botSpeedGuard({ minIntervalMs: 2000, maxStrikes: 3, actionLabel: 'super_offer_claim' }), async (req, res) => {
    try {
        let userId = req.userId;
        let coins = req.body?.coins;
        let gemsRequired = req.body?.gemsRequired;
        let appName = req.body?.appName;

        const coinsToAddRaw = Math.max(0, Math.trunc(Number(coins) || 0));
        const gemsToDeduct = Math.max(0, Math.trunc(Number(gemsRequired) || 0));

        if (!userId) {
            return res.status(400).json({ success: false, message: 'Missing userId' });
        }

        await connectMongo();

        const user = await User.findOne({
            $or: [
                { userId: String(userId).trim() },
                { email: String(userId).trim() },
                { gmail: String(userId).trim() }
            ]
        });
        if (!user) {
            return res.status(404).json({ success: false, message: 'User not found' });
        }
        if (user.isBlocked || user.account_deleted || user.isGuest || user.isAnonymous) {
            return res.status(403).json({ success: false, message: 'Account restricted or guest' });
        }

        const appDataDoc = await AppData.findOne();
        const superOfferConfig = (appDataDoc && appDataDoc.config && appDataDoc.config.superOfferConfig)
            ? appDataDoc.config.superOfferConfig
            : (appDataDoc && appDataDoc.superOfferConfig ? appDataDoc.superOfferConfig : {});

        // 🔒 Server-side coin validation: cap/derive coins from snapshot or superOfferConfig
        const reqSuperOfferIdPre = String(req.body?.superOfferId || '').trim();
        const existingSnapshotPre = await snapshotService.getActiveSnapshot(String(user.userId || userId).trim());
        const serverConfiguredReward = Number(
            existingSnapshotPre?.reward ??
            superOfferConfig?.reward ??
            100
        );
        const maxAllowedCoins = (!isNaN(serverConfiguredReward) && serverConfiguredReward > 0) ? Math.trunc(serverConfiguredReward) : 100;
        const coinsToAdd = (coinsToAddRaw > 0 && coinsToAddRaw <= maxAllowedCoins) ? coinsToAddRaw : maxAllowedCoins;

        const reqMethod = String(req.body?.method || '').toLowerCase();

        // 🔒 Already Installed Check (Admin Toggle: block if user already completed or has this package in progress)
        const reqPackageNameForDup = String(req.body?.packageName || '').trim();
        const isAlreadyInstalledCheckEnabled = Boolean(
            superOfferConfig?.alreadyInstalledCheck === true ||
            superOfferConfig?.alreadyInstalledCheck === 'true'
        );
        if (isAlreadyInstalledCheckEnabled && reqPackageNameForDup && reqMethod !== 'method1') {
            const dupUids = [String(user.userId || userId).trim(), String(userId).trim()];
            if (user.email) dupUids.push(String(user.email).trim());
            if (user.gmail) dupUids.push(String(user.gmail).trim());
            const existingPkgHistory = await SuperOfferHistory.findOne({
                $or: [
                    { userId: { $in: dupUids } },
                    { userEmail: { $in: dupUids } },
                ],
                packageName: reqPackageNameForDup,
                status: { $in: ['completed', 'approved', 'pending', 'pending_proof', 'in_progress'] },
            }).lean();

            if (existingPkgHistory) {
                return res.status(200).json({
                    success: false,
                    alreadyInstalled: true,
                    message: 'Already installed! Please install a new app.',
                });
            }
        }

        // 1. Rapid deduplication check
        const justClaimed = await RewardHistory.findOne({
            userId,
            provider: 'Super Offer',
            createdAt: { $gte: new Date(Date.now() - 15 * 1000) }
        }).lean();

        if (justClaimed) {
            return res.status(400).json({
                success: false,
                limitReached: true,
                message: 'Super Offer was already claimed just now.'
            });
        }

        // 2. Cooldown limit check (bypassed if already unlocked with gems or claiming method1 ad reward)
        if (!user.isSuperOfferUnlocked && reqMethod !== 'method1') {
            const limitType = user.superOfferAssignType === 'daily' ? 'daily' : 'hours';
            const effectiveAssignedAt = user.superOfferAssignedAt ? new Date(user.superOfferAssignedAt) : null;

            if (limitType === 'daily') {
                const now = new Date();
                const istOffset = 5.5 * 60 * 60 * 1000;
                const istNow = new Date(now.getTime() + istOffset);
                const startOfIstDay = new Date(Date.UTC(istNow.getUTCFullYear(), istNow.getUTCMonth(), istNow.getUTCDate(), 0, 0, 0) - istOffset);
                const effectiveQueryTimeframe = effectiveAssignedAt && effectiveAssignedAt > startOfIstDay ? effectiveAssignedAt : startOfIstDay;

                const superOfferClaimsToday = await RewardHistory.countDocuments({
                    userId,
                    provider: 'Super Offer',
                    createdAt: { $gte: effectiveQueryTimeframe }
                });

                const dailyLimit = Number(user.superOfferLimit) || 10;
                if (superOfferClaimsToday >= dailyLimit) {
                    return res.status(400).json({
                        success: false,
                        limitReached: true,
                        message: 'Today Super Offer claim limit reached! Come back tomorrow.'
                    });
                }
            } else {
                const hoursGap = user.superOfferLimit ? Number(user.superOfferLimit) : 60;
                const timeframe = new Date(Date.now() - hoursGap * 60 * 1000);
                const effectiveQueryTimeframe = effectiveAssignedAt && effectiveAssignedAt > timeframe ? effectiveAssignedAt : timeframe;

                const recentClaim = await RewardHistory.findOne({
                    userId,
                    provider: 'Super Offer',
                    createdAt: { $gte: effectiveQueryTimeframe }
                }).lean();

                if (recentClaim) {
                    return res.status(400).json({
                        success: false,
                        limitReached: true,
                        message: 'Super Offer cooldown active! Please wait before claiming again.'
                    });
                }
            }
        }

        // 🔒 Atomic check-and-update in MongoDB to prevent race-condition double claims
        const now = new Date();
        const istOffset = 5.5 * 60 * 60 * 1000;
        const istNow = new Date(now.getTime() + istOffset);
        const todayIstDateStr = istNow.toISOString().split('T')[0];

        const activeMethodFromConfig = Number(superOfferConfig?.activeMethod) || 1;
        const configuredUsageSteps = Array.isArray(superOfferConfig?.usageSteps) ? superOfferConfig.usageSteps : [];
        const isMethod4 = (reqMethod === 'method4' || (reqMethod === '' && activeMethodFromConfig === 4));
        const isMultiStepClaim = isMethod4 || ((reqMethod === 'method3' || (reqMethod === '' && activeMethodFromConfig === 3)) && configuredUsageSteps.length > 0);

        const atomicFilter = {
            _id: user._id,
            isBlocked: { $ne: true },
            account_deleted: { $ne: true },
        };
        const atomicInc = {
            coins: coinsToAdd,
            totalCoins: coinsToAdd,
        };
        if (user.isSuperOfferUnlocked) {
            atomicFilter.isSuperOfferUnlocked = true;
        } else if (gemsToDeduct > 0) {
            if ((user.gems || 0) < gemsToDeduct) {
                return res.status(400).json({
                    success: false,
                    message: 'Insufficient gems balance',
                    gems: user.gems || 0,
                    gemsRequired: gemsToDeduct,
                });
            }
            atomicFilter.gems = { $gte: gemsToDeduct };
            atomicInc.gems = -gemsToDeduct;
        }

        if (!isMultiStepClaim) {
            atomicInc.superOfferClaimsToday = 1;
            atomicInc.completedSuperOffers = 1;
        }

        // 🔒 Extract superOfferId and existing snapshot BEFORE clearing user state!
        const reqSuperOfferId = reqSuperOfferIdPre;
        const existingSnapshot = existingSnapshotPre;
        let effectiveSuperOfferId = reqSuperOfferId || existingSnapshot?.superOfferId || '';
        if (!effectiveSuperOfferId) {
            const cleanPkg = String(req.body?.packageName || '').replace(/[^a-zA-Z0-9]/g, '').substring(0, 15) || 'app';
            effectiveSuperOfferId = 'SO_' + cleanPkg + '_' + Date.now() + '_' + Math.random().toString(36).substring(2, 6);
        }

        const atomicSet = {
            isSuperOfferUnlocked: false,
            superOfferUnlockedAt: null,
            lastActiveAt: now,
        };
        if (!isMultiStepClaim) {
            atomicSet.lastSuperOfferClaim = now;
            atomicSet.superOfferAssignedDateStr = todayIstDateStr;
            atomicSet.superOfferClaimsDateStr = todayIstDateStr;
            const nextGems = parseGemsRequired(superOfferConfig?.gemsRequired, 0);
            if (nextGems > 0) {
                atomicSet.superOfferGemsRequired = nextGems;
            }
        }

        const atomicUser = await User.findOneAndUpdate(
            atomicFilter,
            { $inc: atomicInc, $set: atomicSet },
            { new: true }
        );
        if (!atomicUser) {
            return res.status(400).json({
                success: false,
                message: 'Super Offer already claimed, insufficient gems, or account restricted.'
            });
        }
        user.coins = atomicUser.coins;
        user.totalCoins = atomicUser.totalCoins;
        user.gems = atomicUser.gems;
        user.superOfferClaimsToday = atomicUser.superOfferClaimsToday;
        user.completedSuperOffers = atomicUser.completedSuperOffers;

        // Snapshot status: single-step offer -> completed, multi-step (usage steps / proof remaining) -> pending
        if (existingSnapshot?.superOfferId) {
            await snapshotService.saveSnapshot({
                superOfferId: existingSnapshot.superOfferId,
                snapshot: existingSnapshot,
                status: isMultiStepClaim ? 'pending' : 'completed',
                forceStatus: true,
            }).catch(() => { });
        } else {
            await snapshotService.setActiveSnapshot(String(user.userId || userId).trim(), null, isMultiStepClaim ? 'pending' : 'completed').catch(() => { });
        }

        const updateSetObj = {
            isSuperOfferUnlocked: false,
            superOfferUnlockedAt: null
        };
        if (!isMultiStepClaim) {
            updateSetObj.lastSuperOfferClaim = now;
            updateSetObj.superOfferClaimsToday = user.superOfferClaimsToday;
            updateSetObj.completedSuperOffers = user.completedSuperOffers;
            updateSetObj.superOfferClaimsDateStr = todayIstDateStr;
            updateSetObj.superOfferAssignedDateStr = todayIstDateStr;
        }

        await User.updateOne(
            { _id: user._id },
            { $set: updateSetObj }
        ).catch(() => { });

        let isMultiStepOffer = false;
        let finalSnapshot = null;
        let activeMethodToSave = 1;

        if (reqMethod === 'method3') {
            isMultiStepOffer = true;
            activeMethodToSave = 3;
            finalSnapshot = superOfferConfig ? { ...superOfferConfig, activeMethod: 3, screenshotVerificationEnabled: false, superOfferId: effectiveSuperOfferId } : { activeMethod: 3, screenshotVerificationEnabled: false, superOfferId: effectiveSuperOfferId };
        } else if (reqMethod === 'method4') {
            isMultiStepOffer = true;
            activeMethodToSave = 4;
            finalSnapshot = superOfferConfig ? { ...superOfferConfig, activeMethod: 4, screenshotVerificationEnabled: true, superOfferId: effectiveSuperOfferId } : { activeMethod: 4, screenshotVerificationEnabled: true, superOfferId: effectiveSuperOfferId };
        } else if (reqMethod === 'method2' || reqMethod === 'install_task') {
            isMultiStepOffer = false;
            activeMethodToSave = 2;
            finalSnapshot = { activeMethod: 2, reward: coinsToAdd, superOfferId: effectiveSuperOfferId };
        } else if (reqMethod === 'method1' || reqMethod === 'watch_ad' || reqMethod === 'ad') {
            isMultiStepOffer = false;
            activeMethodToSave = 1;
            finalSnapshot = { activeMethod: 1, reward: coinsToAdd, superOfferId: effectiveSuperOfferId };
        } else {
            const activeMethodNum = Number(superOfferConfig?.activeMethod) || 1;
            activeMethodToSave = activeMethodNum;
            isMultiStepOffer = (activeMethodNum === 3 || activeMethodNum === 4);
            finalSnapshot = superOfferConfig ? { ...superOfferConfig, activeMethod: activeMethodNum, screenshotVerificationEnabled: (activeMethodNum === 4), superOfferId: effectiveSuperOfferId } : { activeMethod: activeMethodNum, screenshotVerificationEnabled: (activeMethodNum === 4), superOfferId: effectiveSuperOfferId };
        }

        const isMethod1 = (activeMethodToSave === 1);

        // 📝 Determine App & Package Name from client or user's active/recent SuperOfferHistory
        let packageName = String(req.body?.packageName || '').trim();
        let appLabelName = String(req.body?.appName || '').trim();

        if (isMethod1) {
            packageName = 'com.superoffer.watchad';
            appLabelName = (superOfferConfig && superOfferConfig.appName && superOfferConfig.appName !== 'Advertiser App')
                ? superOfferConfig.appName
                : 'Watch Video Ad';
        } else if (!packageName || packageName === 'com.advertiser.app' || packageName === 'gamedost') {
            const recentHistory = await SuperOfferHistory.findOne({
                userId,
                packageName: { $nin: ['com.advertiser.app', 'gamedost', 'com.superoffer.watchad', ''] }
            }).sort({ createdAt: -1 }).lean();
            if (recentHistory) {
                packageName = recentHistory.packageName;
                appLabelName = appLabelName || recentHistory.appName;
            }
        }

        const effectiveAppName = appLabelName || (isMethod1 ? 'Watch Video Ad' : 'Advertiser App');
        const effectivePackageName = packageName || (isMethod1 ? 'com.superoffer.watchad' : 'com.advertiser.app');

        // 🤝 Multi-Level Referral Commission Trigger
        try {
            const { processReferralCommission } = require('../../admin/middlewares/referralEngine');
            processReferralCommission(userId, coinsToAdd, 'Super Offer').catch(e => console.error('Commission error:', e.message));
        } catch (commErr) {
            console.error('⚠️ Referral commission trigger error in superOffer:', commErr.message);
        }

        const superOfferOrderId = 'SO_' + Date.now() + '_' + Math.random().toString(36).substring(2, 7);
        const rewardProvider = isMultiStepClaim ? 'Super Offer Step 1' : 'Super Offer';

        await RewardHistory.create({
            appName: effectivePackageName !== 'com.advertiser.app' ? effectivePackageName : (effectiveAppName !== 'Advertiser App' ? effectiveAppName : 'gamedost'),
            userId,
            provider: rewardProvider,
            coins: coinsToAdd,
            gems: -gemsToDeduct,
            rewardType: 'coin',
            orderId: superOfferOrderId,
            offerId: effectiveSuperOfferId || effectivePackageName,
            superOfferId: effectiveSuperOfferId || null,
            createdAt: now,
        });

        if (effectivePackageName && effectivePackageName !== 'gamedost') {
            const claimRecentWindow = { createdAt: { $gte: new Date(Date.now() - 15 * 60 * 1000) } };
            const claimQueryConditions = effectiveSuperOfferId
                ? [{ superOfferId: effectiveSuperOfferId }]
                : [claimRecentWindow];
            const existingInstallHistory = await SuperOfferHistory.findOne({
                userId,
                packageName: effectivePackageName,
                stepType: isMethod1 ? 'ad' : 'install',
                status: { $nin: ['uninstalled', 'removed', 'deducted'] },
                $or: claimQueryConditions
            }).sort({ createdAt: -1 });

            const stepNameVal = isMethod1 ? 'Watch Ad' : 'Install App';
            const stepTypeVal = isMethod1 ? 'ad' : 'install';

            if (existingInstallHistory) {
                if (effectiveSuperOfferId && (!existingInstallHistory.superOfferId || existingInstallHistory.superOfferId.startsWith('so_') || reqSuperOfferId)) {
                    existingInstallHistory.superOfferId = effectiveSuperOfferId;
                }
                existingInstallHistory.status = 'completed';
                existingInstallHistory.coins = coinsToAdd;
                existingInstallHistory.activeMethod = activeMethodToSave;
                existingInstallHistory.stepName = stepNameVal;
                existingInstallHistory.stepType = stepTypeVal;
                existingInstallHistory.configSnapshot = finalSnapshot;
                existingInstallHistory.completedAt = now;
                await existingInstallHistory.save().catch(e => console.error('Error updating SuperOfferHistory in claim:', e));
            } else {
                await SuperOfferHistory.create({
                    userId,
                    userEmail: user.email || user.gmail || '',
                    superOfferId: effectiveSuperOfferId,
                    packageName: effectivePackageName,
                    appName: effectiveAppName,
                    activeMethod: activeMethodToSave,
                    stepNumber: 1,
                    stepName: stepNameVal,
                    stepType: stepTypeVal,
                    status: 'completed',
                    coins: coinsToAdd,
                    usageMinutes: isMethod1 ? 0 : 2,
                    isVerificationEnabled: (activeMethodToSave === 3 || activeMethodToSave === 4),
                    configSnapshot: finalSnapshot,
                    installedAt: now,
                    completedAt: now,
                    createdAt: now,
                }).catch(e => console.error('Error creating SuperOfferHistory in claim:', e));
            }

            if (effectiveSuperOfferId) {
                const claimUidList = [userId, String(userId).trim()];
                if (user.userId) claimUidList.push(String(user.userId).trim());
                if (user.email) claimUidList.push(user.email);
                if (user.gmail) claimUidList.push(user.gmail);

                // Find older pending sessions for this package that are being superseded by the new install
                const olderPendingProofs = await ScreenshotProof.find({
                    $or: [{ userId: { $in: claimUidList } }, { userEmail: { $in: claimUidList } }],
                    packageName: effectivePackageName,
                    superOfferId: { $ne: effectiveSuperOfferId },
                    status: 'pending'
                }).lean();

                for (const oldProof of olderPendingProofs) {
                    await ScreenshotProof.updateOne(
                        { _id: oldProof._id },
                        {
                            $set: {
                                status: 'uninstalled',
                                rejectionReason: 'Super offer restarted with new installation',
                                reviewedAt: now,
                                reviewedBy: 'system'
                            }
                        }
                    ).catch(() => { });

                    if (oldProof.superOfferId) {
                        await SuperOfferHistory.updateMany(
                            {
                                $or: [{ userId: { $in: claimUidList } }, { userEmail: { $in: claimUidList } }],
                                superOfferId: oldProof.superOfferId,
                                status: { $nin: ['uninstalled', 'removed', 'deducted'] }
                            },
                            { $set: { status: 'uninstalled', updatedAt: now } }
                        ).catch(() => { });

                        try {
                            const { handleOfferRemovalDeduction } = require('../../services/superOfferDeductionService');
                            if (typeof handleOfferRemovalDeduction === 'function') {
                                await handleOfferRemovalDeduction(user, effectivePackageName, effectiveAppName, 'uninstalled', oldProof.superOfferId);
                            }
                        } catch (deductErr) {
                            console.error('Error auto-deducting superseded super offer session:', deductErr.message);
                        }
                    }
                }
            }
        }

        if (effectiveAppName && !['gamedost', 'game dost', 'super offer'].includes(String(effectiveAppName).toLowerCase())) {
            const latestUnlock = await RewardHistory.findOne({
                userId,
                provider: 'Super Offer Unlock',
                appName: { $in: ['gamedost', 'game dost', 'Super Offer', null, ''] }
            }).sort({ createdAt: -1 });
            if (latestUnlock) {
                latestUnlock.appName = effectiveAppName;
                await latestUnlock.save().catch(e => console.error('Error saving updated unlock appName in claim:', e));
            }
        }

        // 🌐 Outgoing Postback Trigger
        if (user.publisherRef && user.publisherUid) {
            try {
                const triggerOutgoingPostback = require('../../services/publisherPostbackService');
                triggerOutgoingPostback({
                    user,
                    offerId: 'super_offer_claim',
                    coins: coinsToAdd,
                    eventId: ''
                }).catch(err => console.error("⚠️ S2S Outgoing Postback error:", err.message));
            } catch (loadErr) {
                console.error("⚠️ Failed to load publisherPostbackService:", loadErr.message);
            }
        }

        // 🔔 Send "New Super Offer Available! ⚡" notification on claim
        // In Method 4, DO NOT send notification here! It will ONLY be sent when the user actually submits the screenshot proof in /submit-screenshot.
        if (activeMethodToSave !== 4) {
            try {
                const sendNotificationViaApi = require('../../admin/middlewares/send-notification-api');
                const liveAdmin = await getLiveAdminSuperOfferCoins(effectiveAppName || '');
                const methodTotalCoins = liveAdmin.coins;

                sendNotificationViaApi({
                    userId: String(userId).trim(),
                    title: 'New Super Offer Available! ⚡',
                    body: `Complete new tasks & claim +${methodTotalCoins} coins! Tap to explore. 🎁`,
                    data: {
                        type: 'super_offer',
                        packageName: String(effectivePackageName || '').trim(),
                        appName: String(effectiveAppName || '').trim(),
                    }
                }).catch(pushErr => console.error('⚠️ Push notification error on claim super offer:', pushErr.message));
            } catch (_) { }
        }

        // Track Daily Challenge progress for Super Offer Step 1 & All Steps
        try {
            const { trackDailyChallengeProgress } = require('./dailyChallengeApiRoutes');
            const targetUid = String(user.userId || userId).trim();
            trackDailyChallengeProgress(targetUid, 'super_offer_step1', 1);
            if (!isMultiStepClaim) {
                trackDailyChallengeProgress(targetUid, 'super_offer_all_steps', 1);
                trackDailyChallengeProgress(targetUid, 'super_offer', 1);
            }
        } catch (dcErr) {
            console.error('⚠️ Error tracking daily challenge on super offer claim:', dcErr);
        }

        return res.status(200).json({
            success: true,
            response: 'success',
            message: 'Super Offer claimed successfully!',
            coins: user.coins,
            gems: user.gems,
            superOfferId: effectiveSuperOfferId,
            completedSuperOffers: user.completedSuperOffers,
            lastClaimedAt: now.getTime(),
            eligible: false,
        });
    } catch (error) {
        console.error('🔥 Error in claim-super-offer:', error);
        return res.status(500).json({ success: false, message: 'Internal server error' });
    }
});

module.exports = router;
router.sendNewSuperOfferNotification = sendNewSuperOfferNotification;
router.getLiveAdminSuperOfferCoins = getLiveAdminSuperOfferCoins;
