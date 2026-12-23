const TrackerClick = require('../admin/models/trackerClick');
const User = require('../admin/models/user');

/**
 * Attribution Service
 * Attributes new/syncing users to pending TrackerClick records strictly by referCode + GAID.
 * Strictly avoids loose IP matching to prevent attribution fraud.
 */
async function attributeUser(user, options = {}) {
    try {
        if (!user) return { attributed: false };

        const targetGaid = String(user.gaid || options.gaid || '').trim();
        const targetReferCode = String(options.referCode || options.publisherRef || user.publisherRef || '').trim();
        const targetPubUid = String(options.publisherUid || user.publisherUid || '').trim();

        const orConditions = [];
        if (targetGaid) orConditions.push({ gaid: targetGaid });
        if (targetPubUid) orConditions.push({ publisherUid: targetPubUid });

        if (orConditions.length === 0) {
            return { attributed: false, reason: 'Missing GAID and PubUID' };
        }

        let query = {
            status: 'pending',
            $or: orConditions
        };

        if (options.referCode && String(options.referCode).trim() !== '') {
            query.referCode = String(options.referCode).trim();
        }

        const pendingClick = await TrackerClick.findOne(query).sort({ createdAt: -1 });

        if (pendingClick) {
            // Update TrackerClick to attributed
            pendingClick.status = 'attributed';
            pendingClick.attributedUserId = String(user.userId || user._id);
            pendingClick.attributedAt = new Date();
            await pendingClick.save();

            // Update user publisher attribution if not set
            let userModified = false;
            if (!user.publisherRef || (pendingClick.referCode && user.publisherRef !== pendingClick.referCode)) {
                user.publisherRef = pendingClick.referCode;
                userModified = true;
            }
            if (pendingClick.publisherUid && user.publisherUid !== pendingClick.publisherUid) {
                user.publisherUid = pendingClick.publisherUid;
                userModified = true;
            }

            if (userModified && typeof user.save === 'function') {
                await user.save();
            }

            console.log(`🎯 User ${user.userId || user._id} successfully attributed to Tracker ${pendingClick.referCode} (PubUID: ${pendingClick.publisherUid || user.publisherUid}, GAID: ${targetGaid})`);
            return { attributed: true, click: pendingClick };
        }

        return { attributed: false, reason: 'No matching pending click found' };
    } catch (err) {
        console.error('❌ Attribution Error in attributeUser:', err);
        return { attributed: false, error: err.message };
    }
}

module.exports = {
    attributeUser
};
