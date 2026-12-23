const connectMongo = require('../admin/middlewares/connectMongo');
const DailyTask = require('../admin/models/dailyTask');
const DailyTaskProof = require('../admin/models/dailyTaskProof');
const PostbackLogs = require('../admin/models/postbackLogs');
const User = require('../admin/models/user');
const RewardHistory = require('../admin/models/rewardHistory');

let isRunning = false;

/**
 * Atomically approve a single DailyTaskProof (safe against double-crediting).
 */
async function approveSingleProof(proofId, reviewedBy = 'auto-approve') {
    await connectMongo();

    // Atomic transition from pending -> approved so cron + status-check never double-credit
    const proof = await DailyTaskProof.findOneAndUpdate(
        { _id: proofId, status: 'pending' },
        {
            $set: {
                status: 'approved',
                reviewedAt: new Date(),
                reviewedBy,
            },
        },
        { new: true }
    );

    if (!proof) {
        return { approved: false, reason: 'already_processed' };
    }

    // Fallback coins lookup from DailyTask if proof.coins is 0
    let rewardCoins = Number(proof.coins) || 0;
    if (!rewardCoins) {
        const task = await DailyTask.findOne({ offerId: proof.offerId }).lean();
        if (task) {
            rewardCoins = Number(task.coins) || Number(task.payout) || 0;
            if (rewardCoins > 0) {
                proof.coins = rewardCoins;
                await proof.save().catch(() => {});
            }
        }
    }

    // Clean up any duplicate pending proofs ONLY for this exact user and offer
    if (proof.userId && proof.offerId) {
        await DailyTaskProof.deleteMany({
            _id: { $ne: proof._id },
            userId: proof.userId,
            offerId: proof.offerId,
            status: 'pending',
        }).catch(() => {});
    }

    const formattedAppName = (proof.appName || 'gamedost').toLowerCase().replace(/\s/g, '');

    if (rewardCoins > 0) {
        await User.findOneAndUpdate(
            {
                $or: [
                    { userId: proof.userId },
                    { userId: String(proof.userId).trim() },
                    ...(proof.userEmail ? [{ email: proof.userEmail }] : []),
                ],
            },
            { $inc: { coins: rewardCoins, totalCoins: rewardCoins } },
            { new: true }
        );
    }

    // Create PostbackLogs entry if not already present so mobile app marks task COMPLETED
    const existingLog = await PostbackLogs.findOne({
        appName: formattedAppName,
        userId: proof.userId,
        offerId: proof.offerId,
    });

    if (!existingLog) {
        await PostbackLogs.create({
            appName: formattedAppName,
            userId: proof.userId,
            txnId: `autoproof_${proof._id}_${Date.now()}`,
            offerId: proof.offerId,
            eventId: proof.eventId || '',
            coins: rewardCoins,
            payout: rewardCoins,
            responseStatus: 200,
            payload: { source: 'AUTO_SCREENSHOT_APPROVAL', proofId: String(proof._id) },
            userEmail: proof.userEmail || '',
            completedAt: new Date(),
        });
        await DailyTask.updateOne(
            { offerId: proof.offerId },
            { $inc: { postbackCount: 1, dailyCapCount: 1 } }
        ).catch(() => {});
    }

    // Log Reward History
    if (rewardCoins > 0) {
        try {
            await RewardHistory.create({
                appName: formattedAppName,
                userId: proof.userId,
                provider: proof.offerName ? `Daily Task (${proof.offerName})` : 'Daily Task',
                coins: rewardCoins,
                gems: 0,
                rewardType: 'coin',
                orderId: `DTP_AUTO_${proof._id}_${Date.now()}`,
                offerId: proof.offerId,
                eventId: proof.eventId || null,
                reason: 'Screenshot verification auto-approved',
            });
        } catch (_) {}
    }

    // Send Push Notification
    try {
        const { sendNotificationViaApi } = require('../admin/middlewares/send-notification-api');
        if (typeof sendNotificationViaApi === 'function') {
            await sendNotificationViaApi({
                title: 'Offer Reward Credited!',
                body: `Your verification for "${proof.offerName || 'Daily Task'}" was approved! ${rewardCoins} coins credited to your wallet.`,
                userId: proof.userId,
            });
        }
    } catch (pushErr) {
        console.error('⚠️ Push notification error auto-approving proof:', pushErr.message);
    }

    return { approved: true, rewardCoins };
}

async function processDueAutoApprovals() {
    if (isRunning) return;
    isRunning = true;
    try {
        await connectMongo();
        const dueProofs = await DailyTaskProof.find({
            status: 'pending',
            autoApproveAt: { $ne: null, $lte: new Date() },
        })
            .select('_id')
            .limit(50)
            .lean();

        for (const p of dueProofs) {
            try {
                await approveSingleProof(p._id, 'auto-approve');
            } catch (err) {
                console.error('⚠️ Error auto-approving proof:', p._id, err.message);
            }
        }
    } catch (err) {
        console.error('⚠️ screenshotAutoApproveService error:', err.message);
    } finally {
        isRunning = false;
    }
}

function startScreenshotAutoApproveCron() {
    // Run every 30 seconds
    setInterval(() => {
        processDueAutoApprovals();
    }, 30 * 1000);
    console.log('✅ Screenshot auto-approve scheduler started (30s interval)');
}

module.exports = {
    approveSingleProof,
    processDueAutoApprovals,
    startScreenshotAutoApproveCron,
};
