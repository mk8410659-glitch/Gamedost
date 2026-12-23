const express = require('express');
const router = express.Router();
const connectMongo = require('../../admin/middlewares/connectMongo');
const verifyAuthToken = require('../../admin/middlewares/verifyAuthToken');
const cryptoMiddleware = require('../../admin/middlewares/cryptoMiddleware');
const rateLimiter = require('../../admin/middlewares/rateLimiter');
const syncRateLimiter = rateLimiter({
    windowMs: 60 * 1000,
    max: 5,
    keyPrefix: 'sync-limit',
    keyGenerator: (req) => req.ip || req.headers['x-forwarded-for'] || 'global-sync'
});
const User = require('../../admin/models/user');
const AppData = require('../../admin/models/appData');
const BattleConfig = require('../../admin/models/battleConfig');
const { attributeUser } = require('../../services/attributionService');
const snapshotService = require('../../services/superOfferSnapshotService');
const crypto = require('crypto');
const fs = require('fs');
const path = require('path');

// Helper to load Server Public Key
function getServerPublicKey() {
    try {
        const pubKeyPath = path.join(__dirname, '../../keys/server_public.pem');
        if (fs.existsSync(pubKeyPath)) {
            return fs.readFileSync(pubKeyPath, 'utf8');
        }
    } catch (e) {
        console.error('Error reading Server Public Key:', e);
    }
    return '';
}

// Helper to generate and set user RSA keys
async function ensureUserKeys(user, deviceId) {
    if (user.clientPublicKey && user.clientPrivateKeyEncrypted) {
        // Already generated, decrypt backup private key to return
        const masterSecret = process.env.MASTER_API_KEY || '';
        const sessionKey = cryptoMiddleware.deriveSessionKey(user.userId, deviceId || user.deviceId || '');
        let decryptedPrivateKey = cryptoMiddleware.ChCrypto.decrypt(user.clientPrivateKeyEncrypted, sessionKey);

        // Fallback checks
        if (!decryptedPrivateKey) {
            decryptedPrivateKey = cryptoMiddleware.ChCrypto.decrypt(user.clientPrivateKeyEncrypted, masterSecret);
        }

        if (decryptedPrivateKey) {
            return {
                clientPrivateKey: decryptedPrivateKey,
                serverPublicKey: getServerPublicKey()
            };
        }
    }

    // Generate new key pair
    try {
        const { privateKey, publicKey } = crypto.generateKeyPairSync('rsa', {
            modulusLength: 2048,
            publicKeyEncoding: {
                type: 'spki',
                format: 'pem'
            },
            privateKeyEncoding: {
                type: 'pkcs8',
                format: 'pem'
            }
        });

        const sessionKey = cryptoMiddleware.deriveSessionKey(user.userId, deviceId || user.deviceId || '');
        const encryptedPrivateKey = cryptoMiddleware.ChCrypto.encrypt(privateKey, sessionKey);

        user.clientPublicKey = publicKey;
        user.clientPrivateKeyEncrypted = encryptedPrivateKey;
        await user.save();

        return {
            clientPrivateKey: privateKey,
            serverPublicKey: getServerPublicKey()
        };
    } catch (err) {
        console.error('Error generating client key pair:', err);
        return null;
    }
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

    if (str.includes(',')) {
        const parts = str.split(',')
            .map(p => parseInt(p.trim(), 10))
            .filter(n => !isNaN(n) && n >= 0);
        if (parts.length > 0) {
            return parts[Math.floor(Math.random() * parts.length)];
        }
    }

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

async function getFreshDailySuperOfferFields(user, todayIstDateStr, istOffset) {
    const assignedIstDateStr = user.superOfferAssignedAt
        ? new Date(new Date(user.superOfferAssignedAt).getTime() + istOffset).toISOString().split('T')[0]
        : '';
    if (user.superOfferAssignedDateStr === todayIstDateStr && assignedIstDateStr === todayIstDateStr) {
        return null;
    }

    const appDataDoc = await AppData.findOne({ key: 'appData' }).lean() || await AppData.findOne({}).lean();
    const rawConfig = appDataDoc?.config || appDataDoc || {};
    const superOfferConfig = (rawConfig.superOfferConfig && typeof rawConfig.superOfferConfig === 'object')
        ? rawConfig.superOfferConfig
        : ((appDataDoc?.superOfferConfig && typeof appDataDoc.superOfferConfig === 'object') ? appDataDoc.superOfferConfig : {});

    const limitType = superOfferConfig.limitType || 'hours';
    const userSuperOfferLimit = limitType === 'hours'
        ? parseNumberOrRange(superOfferConfig.hoursGap || '8', 8)
        : parseNumberOrRange(superOfferConfig.superOfferDailyLimit || superOfferConfig.dailyLimit || '10', 10);
    const freshGemsRequired = parseGemsRequired(superOfferConfig.gemsRequired, 0);

    snapshotService.setActiveSnapshot(String(user.userId || ''), null, 'expired').catch(() => { });

    return {
        superOfferAssignType: limitType,
        superOfferLimit: userSuperOfferLimit,
        superOfferGemsRequired: freshGemsRequired,
        superOfferClaimsToday: 0,
        lastSuperOfferClaim: null,
        isSuperOfferUnlocked: false,
        superOfferUnlockedAt: null,
        superOfferAssignedAt: new Date(),
        superOfferAssignedDateStr: todayIstDateStr,
    };
}

// Helper to safely extract client IP address (Cloudflare, Reverse Proxy, or Direct)
function getClientIp(req) {
    let ip = req.headers['cf-connecting-ip'] ||
        req.headers['x-forwarded-for']?.split(',')[0] ||
        req.headers['x-real-ip'] ||
        req.ip ||
        req.socket?.remoteAddress ||
        '';
    ip = String(ip).trim();
    if (ip.startsWith('::ffff:')) {
        ip = ip.substring(7);
    }
    return ip;
}

// User Sync API
router.post(['/sync', '/user-sync'], cryptoMiddleware, syncRateLimiter, verifyAuthToken, async (req, res) => {
    try {
        await connectMongo();
        const userId = req.userId;
        const { email, name, photoUrl, deviceId, gaid, isGuest, deviceInfo, publisherRef, publisherUid } = req.body;

        let user = null;
        if (userId) {
            user = await User.findOne({ userId });
        }
        if (!user && email) {
            const cleanEmail = String(email).trim().toLowerCase();
            user = await User.findOne({
                $or: [
                    { email: cleanEmail },
                    { email: { $regex: new RegExp(`^${cleanEmail}$`, 'i') } },
                    { gmail: cleanEmail },
                    { gmail: { $regex: new RegExp(`^${cleanEmail}$`, 'i') } }
                ]
            });
            if (user && userId && !user.userId) {
                user.userId = userId;
                await user.save();
            }
        }
        if (user) {
            if (user.account_deleted) {
                return res.status(403).json({ success: false, isDeleted: true, message: 'Account is deleted' });
            }
            if (user.isBlocked || user.blocked) {
                return res.status(403).json({ success: false, isBlocked: true, blockReason: user.blockReason || '', message: 'Account is blocked' });
            }
            let updated = false;

            const clientIp = getClientIp(req);
            if (clientIp && user.ipAddress !== clientIp) {
                user.ipAddress = clientIp;
                updated = true;
            }

            const now = new Date();
            const istOffset = 5.5 * 60 * 60 * 1000;
            const todayIstDateStr = new Date(now.getTime() + istOffset).toISOString().split('T')[0];

            if (user.lastStreakDateStr && user.lastStreakDateStr !== todayIstDateStr) {
                const yesterdayObj = new Date(now.getTime() + istOffset - 24 * 60 * 60 * 1000);
                const yesterdayIstDateStr = yesterdayObj.toISOString().split('T')[0];

                if (user.lastStreakDateStr === yesterdayIstDateStr && user.streakClaimed) {
                    user.streak = Number(user.streak || 1) >= 7 ? 1 : Number(user.streak || 1) + 1;
                } else if (user.lastStreakDateStr !== yesterdayIstDateStr) {
                    user.streak = 1;
                }
                user.streakClaimed = false;
                updated = true;
            }

            // 1. Check Super Offer assigned date
            const freshSoFields = await getFreshDailySuperOfferFields(user, todayIstDateStr, istOffset);
            if (freshSoFields) {
                Object.assign(user, freshSoFields);
                updated = true;
            }

            // 2. Check Diamond Catch assigned date
            if (user.gameAssignedDateStr !== todayIstDateStr) {
                const appDataDoc = await AppData.findOne({ key: 'appData' }).lean();
                const superOfferConfig = appDataDoc?.config?.superOfferConfig || {};

                const userGameDailyLimit = parseNumberOrRange(superOfferConfig.gameDailyLimit);
                const gameInstallTriggerAt = parseNumberOrRange(superOfferConfig.gameInstallTaskTriggerLimit);

                user.gameDailyLimit = userGameDailyLimit;
                user.superOfferGameInstallTriggerAt = gameInstallTriggerAt;
                user.gameClaimsToday = 0;
                user.gameAssignedAt = new Date();
                user.gameAssignedDateStr = todayIstDateStr;
                updated = true;
            }

            // 3. Check Battle Install Task assigned date
            if (user.battleInstallTaskAssignedDateStr !== todayIstDateStr) {
                const configDoc = await BattleConfig.findOne({ key: 'battleConfig' }).lean() || {};
                const assignedCount = parseNumberOrRange(configDoc.battleInstallTaskCount, 0);
                const dailyLimitRaw = parseNumberOrRange(configDoc.battleDailyLimit, 0);
                const dailyLimit = dailyLimitRaw === 0 ? -1 : dailyLimitRaw;
                user.battleInstallTaskNumber = assignedCount;
                user.battleInstallTaskCompletedToday = false;
                user.freeBattlesJoinedToday = 0;
                user.battlesJoinedToday = 0;
                user.battleDailyLimit = dailyLimit;
                user.battleInstallTaskAssignedDate = new Date();
                user.battleInstallTaskAssignedDateStr = todayIstDateStr;
                updated = true;
            }

            if (deviceId && user.deviceId !== deviceId) {
                user.deviceId = deviceId;
                updated = true;
            }
            if (gaid && user.gaid !== gaid) {
                user.gaid = gaid;
                updated = true;
            }
            if (publisherRef && user.publisherRef !== publisherRef) {
                user.publisherRef = publisherRef;
                updated = true;
            }
            if (publisherUid && user.publisherUid !== publisherUid) {
                user.publisherUid = publisherUid;
                updated = true;
            }
            if (user.isGuest && (isGuest === false || isGuest === 'false')) {
                user.isGuest = false;
                if (email && String(email).trim()) {
                    user.email = String(email).trim().toLowerCase();
                }
                if (name && (!user.displayName || user.displayName === 'Guest User')) {
                    user.displayName = name;
                }
                if (photoUrl) {
                    user.photoUrl = photoUrl;
                }
                updated = true;
            }
            if (deviceInfo) {
                if (deviceInfo.isRooted !== undefined) user.isRooted = !!deviceInfo.isRooted;
                if (deviceInfo.isEmulator !== undefined) user.isEmulator = !!deviceInfo.isEmulator;
                if (deviceInfo.isVpnActive !== undefined) user.isVpnActive = !!deviceInfo.isVpnActive;
                if (deviceInfo.isDeveloperOptions !== undefined) user.isDeveloperOptions = !!deviceInfo.isDeveloperOptions;
                if (deviceInfo.isMockLocation !== undefined) user.isMockLocation = !!deviceInfo.isMockLocation;
                if (deviceInfo.physicalDeviceId) user.physicalDeviceId = String(deviceInfo.physicalDeviceId);
                updated = true;
            }
            if (updated) {
                await user.save();
            }

            // Attribution check for S2S clicks
            if (user.gaid || gaid) {
                try {
                    await attributeUser(user, {
                        gaid: gaid || user.gaid,
                        referCode: publisherRef || user.publisherRef,
                        publisherUid: publisherUid || user.publisherUid
                    });
                } catch (attrErr) {
                    console.error('⚠️ Attribution check error on sync:', attrErr.message);
                }
            }

            // Generate/load client keys for hybrid envelope encryption
            const keyInfo = await ensureUserKeys(user, deviceId);

            return res.json({
                success: true,
                exists: true,
                user,
                ...(keyInfo ? {
                    clientPrivateKey: keyInfo.clientPrivateKey,
                    serverPublicKey: keyInfo.serverPublicKey
                } : {})
            });
        }

        if (deviceId && !isGuest) {
            const deviceAccountsCount = await User.countDocuments({ deviceId, isGuest: false });
            if (deviceAccountsCount >= 1) {
                const existingAccounts = await User.find({ deviceId, isGuest: false }).select('email').lean();
                const emails = existingAccounts.map(u => u.email).filter(Boolean);
                return res.status(400).json({
                    success: false,
                    deviceLimitExceeded: true,
                    emails,
                    message: 'Device account limit exceeded'
                });
            }
        }

        return res.json({ success: true, exists: false });
    } catch (err) {
        console.error('❌ User sync error:', err);
        return res.status(500).json({ success: false, message: 'Failed to sync user data' });
    }
});

// Save User Details API
router.post(['/save-details', '/save-user-details'], cryptoMiddleware, verifyAuthToken, async (req, res) => {
    try {
        await connectMongo();
        const userId = req.userId;
        const { name, email, photoUrl, mobileNo, gender, country, referralCode, inputReferralCode, deviceId, gaid, publisherRef, publisherUid, installReferrer, isGoogleAds: inputIsGoogleAds } = req.body;
        const clientIp = getClientIp(req);

        const isGoogleAdsUser = Boolean(
            inputIsGoogleAds === true ||
            inputIsGoogleAds === 'true' ||
            (installReferrer && /gclid|utm_medium=cpc|googleads|googleadwords|adwords/i.test(String(installReferrer))) ||
            (inputReferralCode && /^(googleads|gads|google_ads)$/i.test(String(inputReferralCode).trim()))
        );
        const userAcquisitionSource = isGoogleAdsUser ? 'Google Ads' : (installReferrer ? String(installReferrer).slice(0, 200) : 'Organic');

        let user = await User.findOne({ userId });

        if (!user) {
            const isGuestAccount = req.body.isGuest === true || req.body.isGuest === 'true';

            // 🛡️ Device ID validation & per-device account limit
            const cleanDeviceId = String(deviceId || '').trim();
            const isRepeatedCharDevice = cleanDeviceId.length > 0 && /^(.)\1+$/.test(cleanDeviceId);
            const isDummyDevice = /^(test|dummy|unknown|null|undefined|android|emulator)/i.test(cleanDeviceId);
            if (!cleanDeviceId || cleanDeviceId.length < 8 || isRepeatedCharDevice || isDummyDevice) {
                return res.status(400).json({
                    success: false,
                    message: 'Invalid device identifier. Registration blocked.'
                });
            }

            const existingDeviceAccounts = await User.countDocuments({
                deviceId: cleanDeviceId,
                account_deleted: { $ne: true }
            });
            if (existingDeviceAccounts >= 3) {
                return res.status(403).json({
                    success: false,
                    message: 'Maximum account limit reached for this device.'
                });
            }

            // 🛡️ IP signup rate limit (max 5 new signups per IP in 15 minutes)
            if (clientIp && !['127.0.0.1', '::1', 'localhost'].includes(clientIp)) {
                const fifteenMinsAgo = new Date(Date.now() - 15 * 60 * 1000);
                const recentIpSignups = await User.countDocuments({
                    ipAddress: clientIp,
                    createdAt: { $gte: fifteenMinsAgo }
                });
                if (recentIpSignups >= 5) {
                    return res.status(429).json({
                        success: false,
                        message: 'Too many accounts created from this network. Please try again later.'
                    });
                }
            }

            const userEmail = isGuestAccount ? '' : ((email && String(email).trim()) ? String(email).trim() : '');
            const finalReferralCode = referralCode || Math.random().toString(36).substring(2, 8).toUpperCase();

            // Fetch Welcome/Signup coins and Bonus Trigger Mode from AppData config
            let signupCoins = 0;
            let signupBonusMode = 'signup_direct';
            try {
                const appDataDoc = await AppData.findOne({ key: 'appData' }).lean() || await AppData.findOne({}).lean();
                if (appDataDoc) {
                    const cfg = appDataDoc.config || appDataDoc || {};
                    signupCoins = Number(cfg.signupCoins !== undefined ? cfg.signupCoins : (appDataDoc.signupCoins !== undefined ? appDataDoc.signupCoins : 0)) || 0;
                    if (cfg.signupBonusMode || appDataDoc.signupBonusMode) {
                        signupBonusMode = cfg.signupBonusMode || appDataDoc.signupBonusMode;
                    }
                }
            } catch (err) {
                console.error('Error fetching signupCoins config:', err);
            }

            let referredByVal = '';
            let referredVal = false;
            let uplineVal = [];
            let cleanInputCode = inputReferralCode ? String(inputReferralCode).trim() : '';

            // Extract referral code from installReferrer if inputReferralCode is not provided
            if (!cleanInputCode && installReferrer && typeof installReferrer === 'string') {
                const rawRef = installReferrer.trim();
                try {
                    if (rawRef.includes('=')) {
                        const params = new URLSearchParams(rawRef.replace(/^[?#]/, ''));
                        const found = params.get('referrer') ||
                            params.get('refercode') ||
                            params.get('refer_code') ||
                            params.get('referral') ||
                            params.get('ref') ||
                            params.get('utm_content') ||
                            params.get('sub1') ||
                            '';
                        if (found && found.trim()) cleanInputCode = found.trim();
                    } else if (!rawRef.includes('&') && rawRef.length <= 30) {
                        cleanInputCode = rawRef;
                    }
                } catch (_) {}
            }

            if (cleanInputCode && !isGuestAccount) {
                const escapedCode = cleanInputCode.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
                const referrer = await User.findOne({
                    $or: [
                        { referralCode: cleanInputCode },
                        { referralCode: { $regex: new RegExp('^' + escapedCode + '$', 'i') } },
                        { userId: cleanInputCode }
                    ],
                    isGuest: { $ne: true },
                    isBlocked: { $ne: true },
                    account_deleted: { $ne: true }
                });

                if (referrer) {
                    if (
                        referrer.userId !== userId &&
                        referrer.referredBy !== userId &&
                        !(user && user.referralCode && referrer.referredBy === user.referralCode) &&
                        !(Array.isArray(referrer.upline) && (referrer.upline.includes(userId) || (user && user.referralCode && referrer.upline.includes(user.referralCode))))
                    ) {
                        referredByVal = referrer.userId;
                        referredVal = true;
                        uplineVal = [referrer.userId, ...(referrer.upline || [])].slice(0, 3);
                    }
                } else {
                    // 🌟 Universal Refer: If referral code doesn't exist in DB, still accept and record on user account!
                    referredByVal = cleanInputCode;
                    referredVal = true;
                    uplineVal = [];
                }
            } else if (isGoogleAdsUser && !isGuestAccount) {
                // If user came via Google Ads and didn't use a specific user's referral code
                referredByVal = 'Google Ads';
                referredVal = true;
                cleanInputCode = 'Google Ads';
                uplineVal = [];
            }

            // Determine awarded bonus coins based on signupBonusMode:
            // Mode 'signup_direct': Direct signup bonus awarded to regular users upon registration.
            // Mode 'referral_code': Referral bonus awarded ONLY when registering via referral code / link.
            // NOTE: Guest accounts receive ZERO bonus coins (no signup bonus, no referral bonus).
            let signupCoinsToAward = 0;
            if (!isGuestAccount) {
                if (signupBonusMode === 'signup_direct') {
                    signupCoinsToAward = signupCoins;
                } else if (signupBonusMode === 'referral_code') {
                    if (referredVal === true) {
                        signupCoinsToAward = signupCoins;
                    }
                }
            }

            const initialCoins = isGuestAccount ? 0 : signupCoinsToAward;

            user = await User.create({
                userId,
                email: userEmail,
                displayName: name || '',
                photoUrl: photoUrl || '',
                mobileNo: mobileNo || '',
                gender: gender || 'Male',
                countryCode: country || 'IN',
                referralCode: finalReferralCode,
                referredBy: referredByVal,
                referred: referredVal,
                appliedReferCode: cleanInputCode,
                upline: uplineVal,
                deviceId: deviceId || '',
                gaid: gaid || '',
                ipAddress: clientIp,
                source: isGoogleAdsUser ? 'Google Ads' : '',
                isGoogleAds: isGoogleAdsUser,
                acquisitionSource: userAcquisitionSource,
                installReferrer: installReferrer ? String(installReferrer).slice(0, 300) : '',
                coins: initialCoins,
                bonusCoins: initialCoins,
                totalCoins: initialCoins,
                gems: 0,
                account_deleted: false,
                isBlocked: false,
                isGuest: isGuestAccount,
                streak: 1,
                streakClaimed: false,
                socialFollowed: [],
                publisherRef: publisherRef || '',
                publisherUid: publisherUid || '',
                firstLogin: new Date(),
                lastActiveAt: new Date(),
                createdAt: new Date()
            });

            // Write to Reward History and send push notification immediately if signupCoinsToAward > 0 (Only non-guest accounts)
            if (!isGuestAccount && signupCoinsToAward > 0) {
                try {
                    const RewardHistory = require('../../admin/models/rewardHistory');
                    const signupOrderId = 'SIGNUP_' + Date.now() + '_' + Math.random().toString(36).substring(2, 7);
                    await RewardHistory.create({
                        appName: 'Game Dost',
                        userId,
                        provider: referredVal ? 'Referral Bonus' : 'Signup Bonus',
                        coins: signupCoinsToAward,
                        gems: 0,
                        rewardType: 'coin',
                        orderId: signupOrderId,
                        createdAt: new Date(),
                    });
                } catch (err) {
                    console.error('Error creating RewardHistory for signup bonus:', err);
                }

                const sendWelcomeNotification = async (targetUid, coinsAmount, isRef) => {
                    try {
                        const { sendNotificationViaApi } = require('../../admin/middlewares/send-notification-api');
                        await sendNotificationViaApi({
                            title: isRef ? 'Referral Bonus Received! 🎉' : 'Welcome Bonus Received! 🎉',
                            body: isRef
                                ? `Congratulations! ${coinsAmount} coins referral bonus added to your wallet.`
                                : `Welcome to Game Dost! ${coinsAmount} coins welcome bonus added to your wallet.`,
                            userId: targetUid,
                            type: 'personal',
                            provider: 'both',
                            data: {
                                type: 'personal',
                                coins: coinsAmount,
                                screen: 'wallet',
                                title: isRef ? 'Referral Bonus Received! 🎉' : 'Welcome Bonus Received! 🎉',
                                body: isRef
                                    ? `Congratulations! ${coinsAmount} coins referral bonus added to your wallet.`
                                    : `Welcome to Game Dost! ${coinsAmount} coins welcome bonus added to your wallet.`
                            }
                        });
                        console.log(`✅ Welcome bonus push notification sent to user: ${targetUid} (+${coinsAmount} coins)`);
                    } catch (err) {
                        console.error('Error sending welcome bonus notification:', err?.message || err);
                    }
                };

                // Immediate send
                sendWelcomeNotification(userId, signupCoinsToAward, referredVal);

                // Small fallback delay to guarantee delivery if device socket / subscription was still connecting
                setTimeout(() => {
                    sendWelcomeNotification(userId, signupCoinsToAward, referredVal).catch(() => {});
                }, 2500);
            }

            // Attribution check for S2S clicks on new user registration
            if (user.gaid || gaid) {
                try {
                    await attributeUser(user, {
                        gaid: gaid || user.gaid,
                        referCode: publisherRef || inputReferralCode || user.publisherRef,
                        publisherUid: publisherUid || user.publisherUid
                    });
                } catch (attrErr) {
                    console.error('⚠️ Attribution check error on registration:', attrErr.message);
                }
            }
        } else {
            const wasGuest = user.isGuest === true;
            const isNowRegistered = wasGuest && (req.body.isGuest === false || req.body.isGuest === 'false');

            if (isNowRegistered) {
                user.isGuest = false;
                if (email && String(email).trim()) {
                    user.email = String(email).trim().toLowerCase();
                }

                // Check and award Welcome/Signup bonus if converting from guest and hasn't received it yet
                let signupCoins = 0;
                let signupBonusMode = 'signup_direct';
                try {
                    const appDataDoc = await AppData.findOne({ key: 'appData' }).lean() || await AppData.findOne({}).lean();
                    if (appDataDoc) {
                        const cfg = appDataDoc.config || appDataDoc || {};
                        signupCoins = Number(cfg.signupCoins !== undefined ? cfg.signupCoins : (appDataDoc.signupCoins !== undefined ? appDataDoc.signupCoins : 0)) || 0;
                        if (cfg.signupBonusMode || appDataDoc.signupBonusMode) {
                            signupBonusMode = cfg.signupBonusMode || appDataDoc.signupBonusMode;
                        }
                    }
                } catch (err) { }

                let signupCoinsToAward = 0;
                if (signupBonusMode === 'signup_direct') {
                    signupCoinsToAward = signupCoins;
                } else if (signupBonusMode === 'referral_code' && user.referred) {
                    signupCoinsToAward = signupCoins;
                }

                if (signupCoinsToAward > 0 && (!user.bonusCoins || user.bonusCoins === 0)) {
                    user.coins = (user.coins || 0) + signupCoinsToAward;
                    user.bonusCoins = (user.bonusCoins || 0) + signupCoinsToAward;
                    user.totalCoins = (user.totalCoins || 0) + signupCoinsToAward;

                    try {
                        const RewardHistory = require('../../admin/models/rewardHistory');
                        const signupOrderId = 'SIGNUP_' + Date.now() + '_' + Math.random().toString(36).substring(2, 7);
                        await RewardHistory.create({
                            appName: 'Game Dost',
                            userId: user.userId,
                            provider: user.referred ? 'Referral Bonus' : 'Signup Bonus',
                            coins: signupCoinsToAward,
                            gems: 0,
                            rewardType: 'coin',
                            orderId: signupOrderId,
                            createdAt: new Date(),
                        });
                    } catch (e) { }

                    const sendWelcomeConversionNotification = async () => {
                        try {
                            const { sendNotificationViaApi } = require('../../admin/middlewares/send-notification-api');
                            await sendNotificationViaApi({
                                title: user.referred ? 'Referral Bonus Received! 🎉' : 'Welcome Bonus Received! 🎉',
                                body: user.referred
                                    ? `Congratulations! ${signupCoinsToAward} coins referral bonus added to your wallet.`
                                    : `Welcome to Game Dost! ${signupCoinsToAward} coins welcome bonus added to your wallet.`,
                                userId: user.userId,
                                type: 'personal',
                                provider: 'both',
                                data: {
                                    type: 'personal',
                                    coins: signupCoinsToAward,
                                    screen: 'wallet',
                                    title: user.referred ? 'Referral Bonus Received! 🎉' : 'Welcome Bonus Received! 🎉',
                                    body: user.referred
                                        ? `Congratulations! ${signupCoinsToAward} coins referral bonus added to your wallet.`
                                        : `Welcome to Game Dost! ${signupCoinsToAward} coins welcome bonus added to your wallet.`
                                }
                            });
                            console.log(`✅ Welcome bonus push notification sent to converted user: ${user.userId} (+${signupCoinsToAward} coins)`);
                        } catch (e) {
                            console.error('Error sending welcome bonus notification on conversion:', e?.message || e);
                        }
                    };

                    sendWelcomeConversionNotification();
                    setTimeout(() => {
                        sendWelcomeConversionNotification().catch(() => {});
                    }, 2500);
                }
            }
            if (name) user.displayName = name;
            if (mobileNo) user.mobileNo = mobileNo;
            if (gender) user.gender = gender;
            if (country) user.countryCode = country;
            if (deviceId) user.deviceId = deviceId;
            if (gaid) user.gaid = gaid;
            if (publisherRef) user.publisherRef = publisherRef;
            if (publisherUid) user.publisherUid = publisherUid;
            if (clientIp) user.ipAddress = clientIp;

            // Apply referral code if user is not referred yet
            if (!user.referredBy && !user.referred && !user.isGuest) {
                let codeToApply = inputReferralCode ? String(inputReferralCode).trim() : '';
                if (!codeToApply && installReferrer && typeof installReferrer === 'string') {
                    const rawRef = installReferrer.trim();
                    try {
                        if (rawRef.includes('=')) {
                            const params = new URLSearchParams(rawRef.replace(/^[?#]/, ''));
                            const found = params.get('referrer') ||
                                params.get('refercode') ||
                                params.get('refer_code') ||
                                params.get('referral') ||
                                params.get('ref') ||
                                params.get('utm_content') ||
                                params.get('sub1') ||
                                '';
                            if (found && found.trim()) codeToApply = found.trim();
                        } else if (!rawRef.includes('&') && rawRef.length <= 30) {
                            codeToApply = rawRef;
                        }
                    } catch (_) {}
                }

                if (codeToApply) {
                    const escapedCode = codeToApply.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
                    const referrer = await User.findOne({
                        $or: [
                            { referralCode: codeToApply },
                            { referralCode: { $regex: new RegExp('^' + escapedCode + '$', 'i') } },
                            { userId: codeToApply }
                        ],
                        isGuest: { $ne: true },
                        isBlocked: { $ne: true },
                        account_deleted: { $ne: true }
                    });

                    if (referrer && referrer.userId !== user.userId) {
                        user.referredBy = referrer.userId;
                        user.referred = true;
                        user.appliedReferCode = codeToApply;
                        user.upline = [referrer.userId, ...(referrer.upline || [])].slice(0, 3);
                    } else {
                        user.referredBy = codeToApply;
                        user.referred = true;
                        user.appliedReferCode = codeToApply;
                        user.upline = [];
                    }
                } else if (isGoogleAdsUser) {
                    user.referredBy = 'Google Ads';
                    user.referred = true;
                    user.appliedReferCode = 'Google Ads';
                    user.source = 'Google Ads';
                    user.isGoogleAds = true;
                    user.upline = [];
                }
            }

            await user.save();

            // Attribution check for S2S clicks on user update
            if (user.gaid || gaid) {
                try {
                    await attributeUser(user, {
                        gaid: gaid || user.gaid,
                        referCode: publisherRef || user.publisherRef,
                        publisherUid: publisherUid || user.publisherUid
                    });
                } catch (attrErr) {
                    console.error('⚠️ Attribution check error on update:', attrErr.message);
                }
            }
        }

        // Generate/load client keys for hybrid envelope encryption
        const keyInfo = await ensureUserKeys(user, deviceId);

        return res.json({
            success: true,
            user,
            ...(keyInfo ? {
                clientPrivateKey: keyInfo.clientPrivateKey,
                serverPublicKey: keyInfo.serverPublicKey
            } : {})
        });
    } catch (err) {
        console.error('❌ Save user details error:', err);
        return res.status(500).json({ success: false, message: 'Failed to save user details' });
    }
});

// User Profile API
router.all(['/profile', '/user-profile'], verifyAuthToken, async (req, res) => {
    try {
        await connectMongo();
        const userId = req.userId || req.headers['user-id'] || req.headers['x-user-id'] || req.query.userId || req.body?.userId;

        if (!userId) {
            return res.status(400).json({ success: false, message: 'userId is required' });
        }

        let user = await User.findOne({ userId }).lean();

        if (!user) {
            return res.status(404).json({ success: false, message: 'User not found' });
        }

        if (user.account_deleted) {
            return res.status(403).json({ success: false, isDeleted: true, message: 'Account is deleted' });
        }

        if (user.isBlocked || user.blocked) {
            return res.status(403).json({ success: false, isBlocked: true, blockReason: user.blockReason || '', message: 'Account is blocked' });
        }

        const now = new Date();
        const istOffset = 5.5 * 60 * 60 * 1000;
        const todayIstDateStr = new Date(now.getTime() + istOffset).toISOString().split('T')[0];

        if (user.lastStreakDateStr && user.lastStreakDateStr !== todayIstDateStr) {
            const yesterdayObj = new Date(now.getTime() + istOffset - 24 * 60 * 60 * 1000);
            const yesterdayIstDateStr = yesterdayObj.toISOString().split('T')[0];

            let newStreak = Number(user.streak || 1);
            if (user.lastStreakDateStr === yesterdayIstDateStr && user.streakClaimed) {
                newStreak = newStreak >= 7 ? 1 : newStreak + 1;
            } else if (user.lastStreakDateStr !== yesterdayIstDateStr) {
                newStreak = 1;
            }

            await User.updateOne(
                { userId: user.userId },
                { $set: { streak: newStreak, streakClaimed: false } }
            ).catch(() => { });

            user.streak = newStreak;
            user.streakClaimed = false;
        }

        let updatedProfile = false;
        let setFields = {};

        const clientIp = getClientIp(req);
        if (clientIp && user.ipAddress !== clientIp) {
            setFields.ipAddress = clientIp;
            user.ipAddress = clientIp;
            updatedProfile = true;
        }

        // 1. Check Super Offer assigned date
        const freshSoFields = await getFreshDailySuperOfferFields(user, todayIstDateStr, istOffset);
        if (freshSoFields) {
            Object.assign(setFields, freshSoFields);
            Object.assign(user, freshSoFields);
            updatedProfile = true;
        }

        // 2. Check Diamond Catch assigned date
        if (user.gameAssignedDateStr !== todayIstDateStr) {
            const appDataDoc = await AppData.findOne({ key: 'appData' }).lean();
            const superOfferConfig = appDataDoc?.config?.superOfferConfig || {};

            const userGameDailyLimit = parseNumberOrRange(superOfferConfig.gameDailyLimit);
            const gameInstallTriggerAt = parseNumberOrRange(superOfferConfig.gameInstallTaskTriggerLimit);

            setFields.gameDailyLimit = userGameDailyLimit;
            setFields.superOfferGameInstallTriggerAt = gameInstallTriggerAt;
            setFields.gameClaimsToday = 0;
            setFields.gameAssignedAt = new Date();
            setFields.gameAssignedDateStr = todayIstDateStr;
            updatedProfile = true;

            user.gameDailyLimit = userGameDailyLimit;
            user.superOfferGameInstallTriggerAt = gameInstallTriggerAt;
            user.gameClaimsToday = 0;
            user.gameAssignedAt = setFields.gameAssignedAt;
            user.gameAssignedDateStr = todayIstDateStr;
        }

        // 3. Check Battle Install Task assigned date
        if (user.battleInstallTaskAssignedDateStr !== todayIstDateStr) {
            const configDoc = await BattleConfig.findOne({ key: 'battleConfig' }).lean() || {};
            const assignedCount = parseNumberOrRange(configDoc.battleInstallTaskCount, 0);
            const dailyLimitRaw = parseNumberOrRange(configDoc.battleDailyLimit, 0);
            const dailyLimit = dailyLimitRaw === 0 ? -1 : dailyLimitRaw;
            setFields.battleInstallTaskNumber = assignedCount;
            setFields.battleInstallTaskCompletedToday = false;
            setFields.freeBattlesJoinedToday = 0;
            setFields.battlesJoinedToday = 0;
            setFields.battleDailyLimit = dailyLimit;
            setFields.battleInstallTaskAssignedDate = new Date();
            setFields.battleInstallTaskAssignedDateStr = todayIstDateStr;
            updatedProfile = true;

            user.battleInstallTaskNumber = assignedCount;
            user.battleInstallTaskCompletedToday = false;
            user.freeBattlesJoinedToday = 0;
            user.battlesJoinedToday = 0;
            user.battleDailyLimit = dailyLimit;
            user.battleInstallTaskAssignedDate = setFields.battleInstallTaskAssignedDate;
            user.battleInstallTaskAssignedDateStr = todayIstDateStr;
        }

        if (updatedProfile) {
            await User.updateOne({ userId: user.userId }, { $set: setFields }).catch(() => { });
            for (const [k, v] of Object.entries(setFields)) {
                user[k] = v;
            }
        }

        if (user.bonusCoins == null || user.bonusCoins === 0) {
            try {
                const RewardHistory = require('../../admin/models/rewardHistory');
                const bonusHistory = await RewardHistory.find({
                    userId: user.userId,
                    provider: { $in: ['Signup Bonus', 'Referral Bonus'] }
                }).lean();
                if (bonusHistory && bonusHistory.length > 0) {
                    const totalHistoricBonus = bonusHistory.reduce((acc, h) => acc + (Number(h.coins) || 0), 0);
                    const currentCoins = Number(user.coins || 0);
                    const derivedBonus = Math.min(totalHistoricBonus, currentCoins);
                    if (derivedBonus > 0) {
                        user.bonusCoins = derivedBonus;
                        await User.updateOne({ userId: user.userId }, { $set: { bonusCoins: derivedBonus } }).catch(() => { });
                    }
                }
            } catch (_) { }
        }
        user.bonusCoins = Number(user.bonusCoins || 0);

        return res.json({ success: true, user });
    } catch (err) {
        console.error('❌ Get profile error:', err);
        return res.status(500).json({ success: false, message: 'Failed to fetch profile' });
    }
});

// Update Profile API
router.post('/update-profile', verifyAuthToken, async (req, res) => {
    try {
        await connectMongo();
        const userId = req.userId;
        const { mobileNo, displayName, photoUrl } = req.body;
        const clientIp = getClientIp(req);

        const updates = {};
        if (mobileNo !== undefined) updates.mobileNo = mobileNo;
        if (displayName !== undefined) updates.displayName = displayName;
        if (photoUrl !== undefined) updates.photoUrl = photoUrl;
        if (clientIp) updates.ipAddress = clientIp;

        const user = await User.findOneAndUpdate(
            { userId },
            { $set: updates },
            { new: true }
        ).lean();

        return res.json({ success: true, user });
    } catch (err) {
        console.error('❌ Update profile error:', err);
        return res.status(500).json({ success: false, message: 'Failed to update profile' });
    }
});

// Delete Account API
router.post('/delete-account', verifyAuthToken, async (req, res) => {
    try {
        await connectMongo();
        const userId = req.userId;

        await User.findOneAndUpdate(
            { userId },
            { $set: { delete_requested: true, delete_requested_at: new Date() } }
        );

        return res.json({ success: true, message: 'Account deletion request submitted successfully' });
    } catch (err) {
        console.error('❌ Delete account error:', err);
        return res.status(500).json({ success: false, message: 'Failed to delete account' });
    }
});

// Complete Battle Install Task API
router.post('/complete-battle-install-task', verifyAuthToken, cryptoMiddleware, async (req, res) => {
    try {
        await connectMongo();
        const userId = req.userId;

        const user = await User.findOne({ userId });
        if (!user) {
            return res.status(404).json({ success: false, message: 'User not found' });
        }

        const todayIstDateStr = new Date(Date.now() + 5.5 * 60 * 60 * 1000).toISOString().split('T')[0];

        // Ensure date matches today, otherwise reset first
        if (user.battleInstallTaskAssignedDateStr !== todayIstDateStr) {
            const configDoc = await BattleConfig.findOne({ key: 'battleConfig' }).lean() || {};
            const assignedCount = parseNumberOrRange(configDoc.battleInstallTaskCount, 0);
            const dailyLimitRaw = parseNumberOrRange(configDoc.battleDailyLimit, 0);
            const dailyLimit = dailyLimitRaw === 0 ? -1 : dailyLimitRaw;
            user.battleInstallTaskNumber = assignedCount;
            user.battleInstallTaskCompletedToday = false;
            user.freeBattlesJoinedToday = 0;
            user.battlesJoinedToday = 0;
            user.battleDailyLimit = dailyLimit;
            user.battleInstallTaskAssignedDate = new Date();
            user.battleInstallTaskAssignedDateStr = todayIstDateStr;
        }

        user.battleInstallTaskCompletedToday = true;

        await user.save();

        return res.json({ success: true, user });
    } catch (err) {
        console.error('❌ Complete battle install task error:', err);
        return res.status(500).json({ success: false, message: 'Failed to complete task' });
    }
});

// ---------------------------------------------------------
// USER IN-APP NOTIFICATIONS (Managed locally on user device)
// ---------------------------------------------------------
router.get('/notifications', async (req, res) => {
    return res.json({
        success: true,
        notifications: []
    });
});

router.post('/clear-notifications', async (req, res) => {
    return res.json({
        success: true,
        message: 'Notifications cleared successfully'
    });
});

module.exports = router;

