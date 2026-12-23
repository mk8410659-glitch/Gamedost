const mongoose = require('mongoose');
const User = require('../admin/models/user');
const AppData = require('../admin/models/appData');
const RewardHistory = require('../admin/models/rewardHistory');
const SuperOfferHistory = require('../admin/models/superOfferHistory');
const ScreenshotProof = require('../admin/models/screenshotProof');
const PayoutRecord = require('../admin/models/payoutRecord');
const PayoutHistory = require('../admin/models/payoutHistory');
const cacheService = require('./cacheService');

/**
 * Automatically checks and rejects all pending payouts for the user with a clear reason,
 * and refunds the coins back to the user wallet so that the subsequent offer deduction
 * can cleanly subtract the invalid coins.
 * 
 * @param {string[]} uidList - List of user identifiers (userId, email, etc.)
 * @param {string} reason - Rejection reason to record in payout and notify user
 * @param {string} [userEmail] - Optional user email
 * @param {string} [primaryUid] - Primary user ID
 * @returns {Promise<{ rejectedCount: number, refundedCoins: number }>}
 */
async function rejectPendingPayoutsForUser(uidList, reason, userEmail = '', primaryUid = '') {
    let rejectedCount = 0;
    let refundedCoins = 0;
    try {
        const pendingStatusList = ['pending', 'inprogress', 'in_progress', 'PENDING', 'INPROGRESS', 'IN_PROGRESS'];
        const userQuery = {
            $or: [
                { userId: { $in: uidList } },
                { email: { $in: uidList } },
                ...(userEmail ? [{ email: userEmail }] : [])
            ],
            status: { $in: pendingStatusList }
        };

        const [pendingRecords, pendingHistories] = await Promise.all([
            PayoutRecord.find(userQuery).lean(),
            PayoutHistory.find(userQuery).lean()
        ]);

        const payoutMap = new Map();
        for (const p of pendingRecords) {
            if (p && p.orderId) payoutMap.set(p.orderId, p);
        }
        for (const p of pendingHistories) {
            if (p && p.orderId && !payoutMap.has(p.orderId)) payoutMap.set(p.orderId, p);
        }

        if (payoutMap.size === 0) {
            return { rejectedCount: 0, refundedCoins: 0 };
        }

        const now = new Date();
        const updateFields = {
            status: 'failed',
            message: reason || 'Super Offer Rejected: Uninstalled or invalid task. Payment declined.',
            rejectReason: reason || 'Super Offer Rejected: Uninstalled or invalid task. Payment declined.',
            failureReason: reason || 'Super Offer Rejected: Uninstalled or invalid task. Payment declined.',
            processTimestamp: now
        };

        const targetUid = primaryUid || uidList[0] || '';

        for (const [orderId, payout] of payoutMap.entries()) {
            try {
                const coinsToRefund = Number(payout.coins) || 0;
                const payoutUid = String(payout.userId || targetUid).trim();

                // 1. Refund coins back to user wallet
                if (payoutUid && coinsToRefund > 0) {
                    await User.updateOne(
                        {
                            $or: [
                                { userId: payoutUid },
                                { email: payoutUid },
                                { gmail: payoutUid }
                            ]
                        },
                        { $inc: { coins: coinsToRefund } }
                    );
                    refundedCoins += coinsToRefund;
                }

                // 2. Mark payout as failed / rejected in PayoutRecord & PayoutHistory
                await Promise.all([
                    PayoutRecord.updateOne({ orderId }, { $set: updateFields }).catch(() => { }),
                    PayoutHistory.updateOne({ orderId }, { $set: updateFields }).catch(() => { })
                ]);

                // 3. Send notification to user
                if (payoutUid) {
                    try {
                        const { sendNotificationViaApi } = require('../admin/middlewares/send-notification-api');
                        if (typeof sendNotificationViaApi === 'function') {
                            await sendNotificationViaApi({
                                title: 'Payment Declined ❌',
                                body: updateFields.message,
                                userId: payoutUid,
                                data: {
                                    type: 'payout_rejected',
                                    orderId: orderId,
                                    reason: updateFields.message
                                }
                            });
                        }
                    } catch (nErr) {
                        console.warn('[MegaOffer Rejection] Payout rejection notification failed:', nErr.message);
                    }
                }

                rejectedCount++;
                console.log(`[MegaOffer Rejection] Auto-rejected pending payout ${orderId} (${coinsToRefund} coins) for user ${payoutUid}`);
            } catch (err) {
                console.error(`[MegaOffer Rejection] Error auto-rejecting payout ${orderId}:`, err);
            }
        }
    } catch (e) {
        console.error('🔥 Error in rejectPendingPayoutsForUser:', e);
    }
    return { rejectedCount, refundedCoins };
}

/**
 * Handles automatic coin deduction when a Super Offer is uninstalled or removed.
 * Only executes if `enableRemovalDeduction === true` in Super Offer Admin Config.
 * 
 * @param {Object} params
 * @param {string} [params.userId] - User identifier (ID, email, etc.)
 * @param {Object} [params.userDoc] - Optional preloaded Mongoose User document
 * @param {string} params.packageName - Package name of the removed/uninstalled offer
 * @param {string} [params.appName] - Display name of the offer app
 * @param {string} [params.eventType='removed'] - 'removed' or 'uninstalled'
 * @returns {Promise<{ deducted: boolean, coinsDeducted: number, message: string }>}
 */
async function handleOfferRemovalDeduction(arg1, arg2, arg3, arg4, arg5) {
    try {
        let userId, userDoc, packageName, appName, eventType, superOfferId;
        if (arg2 !== undefined && arg2 !== null) {
            // Positional call: (userOrUserId, packageName, appName, eventType, superOfferId)
            if (arg1 && typeof arg1 === 'object' && (arg1.userId || arg1._id)) {
                userDoc = arg1;
                userId = arg1.userId || arg1._id;
            } else {
                userId = arg1;
            }
            packageName = arg2;
            appName = arg3 || arg2;
            eventType = arg4 || 'removed';
            superOfferId = arg5 || '';
        } else if (arg1 && typeof arg1 === 'object') {
            // Single object options call: { userId, userDoc, packageName, appName, eventType, superOfferId }
            userId = arg1.userId;
            userDoc = arg1.userDoc;
            packageName = arg1.packageName;
            appName = arg1.appName || arg1.packageName;
            eventType = arg1.eventType || 'removed';
            superOfferId = arg1.superOfferId || '';
        }

        if (!packageName && !superOfferId) {
            console.log('[SuperOffer Deduction] Missing packageName and superOfferId, skipping deduction');
            return { deducted: false, coinsDeducted: 0, message: 'Missing packageName' };
        }

        // 1. Fetch Super Offer Admin Configuration
        const appDataDoc = (await AppData.findOne({ key: 'appData' }).lean()) || (await AppData.findOne().lean());
        const superOfferConfig = (appDataDoc && appDataDoc.config && appDataDoc.config.superOfferConfig)
            ? appDataDoc.config.superOfferConfig
            : (appDataDoc && appDataDoc.superOfferConfig ? appDataDoc.superOfferConfig : {});

        // 2. Check if admin toggle is enabled (default to true unless explicitly disabled)
        const isDeductionEnabled =
            superOfferConfig.removeCoinDeductionEnabled !== false &&
            superOfferConfig.removeCoinDeductionEnabled !== 'false' &&
            superOfferConfig.enableRemovalDeduction !== false &&
            superOfferConfig.enableRemovalDeduction !== 'false' &&
            superOfferConfig.enableRemovalDeduction !== 0 &&
            superOfferConfig.enableRemovalDeduction !== '0';
        console.log(`[SuperOffer Deduction] Config removeCoinDeductionEnabled:`, superOfferConfig.removeCoinDeductionEnabled, 'enableRemovalDeduction:', superOfferConfig.enableRemovalDeduction, 'isDeductionEnabled:', isDeductionEnabled);
        if (!isDeductionEnabled) {
            console.log(`[SuperOffer Deduction] Removal deduction is disabled in admin settings`);
            return { deducted: false, coinsDeducted: 0, message: 'Removal deduction is disabled in admin settings' };
        }

        // 3. Find User Document
        let user = userDoc;
        const rawUid = userId || (userDoc ? (userDoc.userId || userDoc._id) : null);
        if (!user && rawUid) {
            const orQueries = [
                { userId: String(rawUid).trim() },
                { email: String(rawUid).trim() },
                { gmail: String(rawUid).trim() }
            ];
            if (mongoose.Types.ObjectId.isValid(String(rawUid).trim())) {
                orQueries.push({ _id: new mongoose.Types.ObjectId(String(rawUid).trim()) });
            }
            user = await User.findOne({ $or: orQueries });
        }

        if (!user) {
            console.log(`[SuperOffer Deduction] User not found for userId: ${rawUid}`);
            return { deducted: false, coinsDeducted: 0, message: 'User not found' };
        }

        const normalizedUid = String(user.userId || user._id || rawUid).trim();
        const userEmail = user.email || user.gmail || '';
        const uidList = [normalizedUid];
        if (user.userId) uidList.push(String(user.userId).trim());
        if (user.email) uidList.push(user.email);
        if (user.gmail) uidList.push(user.gmail);
        if (user._id) uidList.push(String(user._id));

        const pkgTrimmed = String(packageName || '').trim();
        const appNameTrimmed = String(appName || packageName || 'Super Offer').trim();
        let soIdTrimmed = String(superOfferId || '').trim();

        // Auto-resolve superOfferId from latest active offer history if not supplied by client
        if (!soIdTrimmed && pkgTrimmed) {
            try {
                const latestOffer = await SuperOfferHistory.findOne({
                    $or: [{ userId: { $in: uidList } }, { userEmail: { $in: uidList } }],
                    packageName: pkgTrimmed,
                    superOfferId: { $exists: true, $ne: '' }
                }).sort({ createdAt: -1 }).lean();
                if (latestOffer && latestOffer.superOfferId) {
                    soIdTrimmed = String(latestOffer.superOfferId).trim();
                    console.log(`[SuperOffer Deduction] Auto-resolved superOfferId from latest history: ${soIdTrimmed}`);
                }
            } catch (_) { }
        }

        // 4. Query to check previous deductions for this specific offer attempt
        const deductionCheckQuery = {
            $and: [
                { $or: [{ userId: { $in: uidList } }, { userEmail: { $in: uidList } }] },
                soIdTrimmed ? { superOfferId: soIdTrimmed } : { packageName: pkgTrimmed },
                {
                    $or: [
                        { stepType: 'deduction' },
                        { status: 'deducted' },
                        { stepName: { $in: ['Super Offer Rejected', 'Mega Offer Rejected', 'Super offer invalid deduction', 'Mega offer invalid deduction'] } }
                    ]
                }
            ]
        };

        // 5. Calculate all coins previously earned from this specific offer attempt
        let totalEarnedCoins = 0;

        // 5a. Sum up unique positive coins earned across steps in SuperOfferHistory
        const histEarnedQuery = {
            $or: [{ userId: { $in: uidList } }, { userEmail: { $in: uidList } }],
            stepType: { $ne: 'deduction' },
            stepName: { $nin: ['Super Offer Rejected', 'Mega Offer Rejected', 'Super offer invalid deduction', 'Mega offer invalid deduction'] },
            coins: { $gt: 0 }
        };
        if (soIdTrimmed) {
            histEarnedQuery.superOfferId = soIdTrimmed;
        } else if (pkgTrimmed) {
            histEarnedQuery.packageName = pkgTrimmed;
        }

        let earnedHistories = await SuperOfferHistory.find(histEarnedQuery).lean();
        if (earnedHistories.length === 0 && !soIdTrimmed && pkgTrimmed) {
            delete histEarnedQuery.superOfferId;
            histEarnedQuery.packageName = pkgTrimmed;
            earnedHistories = await SuperOfferHistory.find(histEarnedQuery).lean();
        }

        // 5a. Sum up positive reward coins from RewardHistory (actual credited rewards)
        const rewardProviderList = [
            'Super Offer',
            'Super Offer Step 1',
            'Super Offer Proof',
            'Super Offer Proof Step 2',
            'Super Offer Usage',
            'Daily Usage Reward',
            'Super Offer App',
            'Super Offer Unlock',
            'Super Offer Task',
            'Mega Offer'
        ];

        let rewardDocs = [];
        if (soIdTrimmed) {
            rewardDocs = await RewardHistory.find({
                userId: { $in: uidList },
                provider: { $in: rewardProviderList },
                $or: [
                    { superOfferId: soIdTrimmed },
                    { offerId: soIdTrimmed }
                ],
                coins: { $gt: 0 }
            }).lean();
        } else {
            rewardDocs = await RewardHistory.find({
                userId: { $in: uidList },
                provider: { $in: rewardProviderList },
                $or: [
                    ...(pkgTrimmed ? [
                        { appName: pkgTrimmed },
                        { packageName: pkgTrimmed },
                        { offerId: pkgTrimmed },
                        { appName: { $regex: new RegExp(`^${pkgTrimmed.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}$`, 'i') } }
                    ] : []),
                    ...(appNameTrimmed ? [
                        { appName: appNameTrimmed },
                        { appName: { $regex: new RegExp(`^${appNameTrimmed.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}$`, 'i') } }
                    ] : [])
                ],
                coins: { $gt: 0 }
            }).lean();
        }

        let rewardHistEarned = 0;
        for (const r of rewardDocs) {
            rewardHistEarned += (Number(r.coins) || 0);
        }

        const hasRewardedProof = rewardDocs.some(r =>
            (r.provider === 'Super Offer Proof' || r.provider === 'Super Offer Proof Step 2') &&
            Number(r.coins) > 0
        );

        // 5b. Sum up unique positive coins earned across steps in SuperOfferHistory
        const stepCoinsMap = new Map();
        for (const h of earnedHistories) {
            if (h.coins && Number(h.coins) > 0) {
                // If screenshot step: ONLY include if screenshot was actually approved & rewarded!
                // NEVER deduct coins for a pending or unapproved screenshot!
                if (h.stepType === 'screenshot') {
                    const isScApproved = (h.status === 'approved' || h.status === 'completed' || hasRewardedProof);
                    if (!isScApproved) {
                        console.log(`[SuperOffer Deduction] Skipping pending/unapproved screenshot step for user ${normalizedUid} on ${pkgTrimmed || soIdTrimmed}`);
                        continue;
                    }
                }

                // If usage step: only include if completed/approved
                if (h.stepType === 'usage' || h.stepType === 'daily_usage') {
                    const isUsageDone = (h.status === 'completed' || h.status === 'approved' || h.completedAt);
                    if (!isUsageDone) {
                        console.log(`[SuperOffer Deduction] Skipping incomplete usage step for user ${normalizedUid} on ${pkgTrimmed || soIdTrimmed}`);
                        continue;
                    }
                }

                const key = `${h.stepType}_${h.stepNumber || 0}`;
                if (!stepCoinsMap.has(key)) {
                    stepCoinsMap.set(key, Number(h.coins) || 0);
                }
            }
        }
        let soHistoryEarned = 0;
        for (const c of stepCoinsMap.values()) {
            soHistoryEarned += c;
        }

        totalEarnedCoins = Math.max(soHistoryEarned, rewardHistEarned);

        // Fallback: If config has install reward and user had at least 1 history record
        if (totalEarnedCoins === 0 && !soIdTrimmed) {
            const anyInstallHist = await SuperOfferHistory.findOne({
                $or: [{ userId: { $in: uidList } }, { userEmail: { $in: uidList } }],
                packageName: pkgTrimmed,
                coins: { $gt: 0 }
            }).lean();
            if (anyInstallHist && anyInstallHist.coins > 0) {
                totalEarnedCoins = Number(anyInstallHist.coins);
            }
        }

        console.log(`[SuperOffer Deduction] Earned coins calculated: soHistoryEarned=${soHistoryEarned}, rewardHistEarned=${rewardHistEarned} => totalEarnedCoins=${totalEarnedCoins}`);

        // Check if user has an active or pending screenshot proof for this offer
        let hasPendingProof = false;
        try {
            const pendingProofDoc = await ScreenshotProof.findOne({
                $or: [{ userId: { $in: uidList } }, { userEmail: { $in: uidList } }],
                $or: [
                    ...(soIdTrimmed ? [{ superOfferId: soIdTrimmed }] : []),
                    ...(pkgTrimmed ? [{ packageName: pkgTrimmed }, { offerId: `super_offer_${pkgTrimmed}` }, { offerId: pkgTrimmed }] : [])
                ],
                status: { $in: ['pending', 'pending_proof'] }
            }).lean();
            if (pendingProofDoc) {
                hasPendingProof = true;
            }
        } catch (_) { }

        if (totalEarnedCoins <= 0) {
            console.log(`[SuperOffer Deduction] No coins earned by ${normalizedUid} for ${pkgTrimmed}, skipping coin deduction.`);
            return { deducted: false, coinsDeducted: 0, message: 'No earned coins to deduct' };
        }

        // Check if deduction was already partially or fully performed
        const pastDeductions = await SuperOfferHistory.find(deductionCheckQuery).lean();
        let alreadyDeducted = 0;
        for (const d of pastDeductions) {
            alreadyDeducted += Math.abs(Number(d.coins) || 0);
        }

        const coinsToDeduct = totalEarnedCoins - alreadyDeducted;
        if (coinsToDeduct <= 0) {
            console.log(`[SuperOffer Deduction] Full deduction already performed (alreadyDeducted=${alreadyDeducted}, totalEarnedCoins=${totalEarnedCoins})`);
            return { deducted: false, coinsDeducted: 0, message: 'Deduction already performed' };
        }

        // 5.5 Auto-reject pending payouts ONLY if user wallet coins < coinsToDeduct
        // Rule: Reject tabhi hoga jab user ke wallet me deduction ke barabar coins nahi honge (user.coins < coinsToDeduct) aur payout pending me hoga!
        const currentWalletCoins = Number(user.coins || 0);
        if (currentWalletCoins < coinsToDeduct) {
            const payoutRejectReason = `Super Offer Rejected - ${appNameTrimmed || pkgTrimmed || 'Super Offer'}: Uninstalled or invalid offer task. Payment declined.`;
            try {
                const { rejectedCount, refundedCoins } = await rejectPendingPayoutsForUser(uidList, payoutRejectReason, userEmail, normalizedUid);
                if (rejectedCount > 0) {
                    console.log(`[SuperOffer Deduction] Insufficient balance (${currentWalletCoins} < ${coinsToDeduct}): Auto-rejected ${rejectedCount} pending payout(s) and refunded ${refundedCoins} coins prior to deduction for ${normalizedUid}`);
                }
            } catch (payoutErr) {
                console.error('⚠️ [SuperOffer Deduction] Error rejecting pending payouts:', payoutErr);
            }
        }

        console.log(`[SuperOffer Deduction] Deducting ${coinsToDeduct} coins (totalEarned=${totalEarnedCoins}, alreadyDeducted=${alreadyDeducted}) from user ${normalizedUid} for ${eventType} offer ${pkgTrimmed}`);

        // 6. Deduct from User Balance
        const updatedUser = await User.findOneAndUpdate(
            {
                $or: [
                    { userId: normalizedUid },
                    { email: userEmail },
                    { gmail: userEmail }
                ]
            },
            {
                $inc: {
                    coins: -coinsToDeduct,
                    totalCoins: -coinsToDeduct
                },
                $set: { lastActiveAt: new Date() }
            },
            { new: true }
        );

        // Ensure coins do not remain negative
        if (updatedUser && updatedUser.coins < 0) {
            await User.updateOne(
                { _id: updatedUser._id },
                { $set: { coins: 0 } }
            );
        }

        // 7. Resolve activeMethod for clear display in history
        let activeMethodNum = 4;
        try {
            const histMethod = await SuperOfferHistory.findOne({
                $or: [{ userId: { $in: uidList } }, { userEmail: { $in: uidList } }],
                ...(soIdTrimmed ? { superOfferId: soIdTrimmed } : { packageName: pkgTrimmed }),
                activeMethod: { $exists: true, $ne: null }
            }).sort({ createdAt: -1 }).lean();
            if (histMethod && histMethod.activeMethod) {
                activeMethodNum = Number(histMethod.activeMethod) || 4;
            }
        } catch (_) { }

        // 8. Create SuperOfferHistory Deduction Entry
        await SuperOfferHistory.create({
            userId: normalizedUid,
            userEmail,
            superOfferId: soIdTrimmed || '',
            packageName: pkgTrimmed,
            appName: appNameTrimmed,
            stepNumber: 99,
            stepName: 'Super Offer Rejected',
            stepType: 'deduction',
            status: 'deducted',
            coins: -coinsToDeduct,
            usageMinutes: 0,
            activeMethod: activeMethodNum,
            method: activeMethodNum,
            isVerificationEnabled: true,
            rejectionReason: coinsToDeduct < totalEarnedCoins
                ? `Super Offer Rejected: -${coinsToDeduct} coins (total -${totalEarnedCoins})`
                : `Super Offer Rejected: -${totalEarnedCoins} coins`,
            completedAt: new Date(),
            createdAt: new Date(),
        });

        // 8. Create RewardHistory Entry
        const orderId = 'SO_INVALID_' + Date.now() + '_' + Math.random().toString(36).substring(2, 7);
        await RewardHistory.create({
            appName: appNameTrimmed || pkgTrimmed || 'Super Offer',
            userId: normalizedUid,
            provider: 'Super Offer Rejected',
            coins: -coinsToDeduct,
            rewardType: 'coin',
            orderId: orderId,
            offerId: soIdTrimmed || orderId,
            superOfferId: soIdTrimmed || null,
            packageName: pkgTrimmed || null,
            timestamp: new Date(),
            createdAt: new Date(),
        });

        // 9. Send Push Notification via Firebase FCM Topic
        try {
            const sendNotifApi = require('../admin/middlewares/send-notification-api');
            const fn = typeof sendNotifApi === 'function' ? sendNotifApi : sendNotifApi?.sendNotificationViaApi;
            if (typeof fn === 'function') {
                const notifTitle = 'Super Offer Rejected';
                const notifBody = `${coinsToDeduct} coins have been deducted from your account.`;
                console.log(`🔔 [SuperOfferDeduction] Sending ${notifTitle} notification to userId=${normalizedUid}`);
                const notifTargets = [normalizedUid];
                if (rawUid && String(rawUid).trim() !== normalizedUid) {
                    notifTargets.push(String(rawUid).trim());
                }
                for (const targetId of notifTargets) {
                    const notifRes = await fn({
                        userId: targetId,
                        title: notifTitle,
                        body: notifBody,
                        type: 'personal',
                        provider: 'both',
                        data: {
                            type: 'super_offer',
                            packageName: pkgTrimmed,
                            appName: appNameTrimmed || pkgTrimmed || 'Super Offer',
                            coins: String(coinsToDeduct),
                        }
                    });
                    console.log(`🔔 [SuperOfferDeduction] Notification result for targetId=${targetId}:`, JSON.stringify(notifRes));
                }
            }
        } catch (notifErr) {
            console.error('⚠️ FCM notification error in deduction:', notifErr.message);
        }

        // 10. Invalidate Redis Caches
        try {
            if (cacheService && cacheService.del) {
                await cacheService.del('so_user_' + normalizedUid);
                await cacheService.del('user_data_' + normalizedUid);
            }
        } catch (_) { }

        return {
            deducted: true,
            coinsDeducted: coinsToDeduct,
            message: `Successfully deducted ${coinsToDeduct} coins for ${eventType} offer`
        };
    } catch (error) {
        console.error('🔥 Error in handleOfferRemovalDeduction:', error);
        return { deducted: false, coinsDeducted: 0, message: error.message };
    }
}

module.exports = {
    handleOfferRemovalDeduction,
    rejectPendingPayoutsForUser,
    deductCoinsForRemovedSuperOffer: handleOfferRemovalDeduction
};
