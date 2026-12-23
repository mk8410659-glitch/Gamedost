const express = require('express');
const adminRouter = express.Router();
const apiRouter = express.Router();
const connectMongo = require('../../admin/middlewares/connectMongo');
const adminAuth = require('../../admin/middlewares/adminAuth');
const cryptoMiddleware = require('../../admin/middlewares/cryptoMiddleware');
const TrackMyUserConfig = require('../../admin/models/trackMyUserConfig');
const TrackMyUserEventLog = require('../../admin/models/trackMyUserEventLog');
const User = require('../../admin/models/user');
const cacheService = require('../../services/cacheService');

const CACHE_KEY = 'global:trackMyUserConfig';
const APP_DATA_CACHE_KEY = 'global:appData';

async function invalidateTrackMyUserCache() {
    try {
        await Promise.all([
            cacheService.del(CACHE_KEY),
            cacheService.del(APP_DATA_CACHE_KEY)
        ]);
    } catch (e) {
        console.error('Error clearing TrackMyUser cache:', e);
    }
}

/**
 * Helper to get or create initial configuration document
 */
async function getOrCreateConfig() {
    await connectMongo();
    let config = await TrackMyUserConfig.findOne({ key: 'trackMyUserConfig' });
    if (!config) {
        config = new TrackMyUserConfig({
            key: 'trackMyUserConfig',
            sdkKey: '',
            isEnabled: false,
            events: [
                {
                    screenName: 'login',
                    actionName: 'login_button_click',
                    eventCode: 'ce_od_reward',
                    isEnabled: true,
                    description: 'Triggered when user logs in or registers'
                },
                {
                    screenName: 'redeem',
                    actionName: 'screen_open',
                    eventCode: 'ce_od_reward',
                    isEnabled: true,
                    description: 'Triggered when user opens Redeem screen'
                }
            ]
        });
        await config.save();
    }
    return config;
}

// -------------------------------------------------------------
// 1. ADMIN ROUTES
// -------------------------------------------------------------

// Render Management UI
adminRouter.get('/trackmyuser', adminAuth, async (req, res) => {
    try {
        const config = await getOrCreateConfig();
        res.render('trackmyuser/manage', {
            activePage: 'trackmyuser',
            admin: req.admin || {},
            config,
            events: config.events || []
        });
    } catch (err) {
        console.error('❌ Error rendering TrackMyUser admin:', err);
        res.status(500).send('Internal Server Error');
    }
});

// Update SDK Settings (SDK Key & Master Toggle)
adminRouter.post('/trackmyuser/sdk-settings', adminAuth, async (req, res) => {
    try {
        const { sdkKey, isEnabled } = req.body;
        const config = await getOrCreateConfig();

        if (sdkKey !== undefined) config.sdkKey = sdkKey.trim();
        if (isEnabled !== undefined) config.isEnabled = isEnabled === true || isEnabled === 'true' || isEnabled === 'on';

        await config.save();
        await invalidateTrackMyUserCache();

        if (req.xhr || req.headers.accept?.includes('application/json')) {
            return res.json({ success: true, message: 'TrackMyUser SDK settings saved successfully' });
        }
        res.redirect('/trackmyuser');
    } catch (err) {
        console.error('❌ Error saving TrackMyUser SDK settings:', err);
        if (req.xhr || req.headers.accept?.includes('application/json')) {
            return res.status(500).json({ success: false, message: 'Failed to update SDK settings' });
        }
        res.redirect('/trackmyuser?error=failed');
    }
});

function parseMilestonesInput(rawMilestones) {
    if (!rawMilestones) return [];
    let list = [];
    if (typeof rawMilestones === 'string') {
        try {
            list = JSON.parse(rawMilestones);
        } catch (_) {
            list = [];
        }
    } else if (Array.isArray(rawMilestones)) {
        list = rawMilestones;
    }
    if (!Array.isArray(list)) return [];
    return list
        .map(item => {
            const count = parseInt(item?.count ?? item?.milestoneCount, 10);
            const code = String(item?.eventCode ?? item?.trackCode ?? '').trim();
            if (!isNaN(count) && count > 0 && code.length > 0) {
                return { count, eventCode: code };
            }
            return null;
        })
        .filter(Boolean)
        .sort((a, b) => a.count - b.count);
}

function parseTriggerCounts(rawInput) {
    if (typeof rawInput === 'number') {
        const n = Math.max(1, Math.trunc(rawInput));
        return { count: n, milestones: [n] };
    }
    if (typeof rawInput === 'string') {
        const parts = rawInput.split(',').map(s => parseInt(s.trim(), 10)).filter(n => !isNaN(n) && n > 0);
        if (parts.length > 1) {
            return { count: parts[0], milestones: parts };
        }
        if (parts.length === 1) {
            return { count: parts[0], milestones: [parts[0]] };
        }
    }
    return { count: 1, milestones: [1] };
}

// Add New Screen Event Mapping
adminRouter.post('/trackmyuser/events/add', adminAuth, async (req, res) => {
    try {
        const { screenName, actionName, eventCode, isEnabled, description, triggerCount, triggerType, mode, milestones } = req.body;
        if (!screenName || !actionName) {
            return res.status(400).json({ success: false, message: 'Screen Name and Action Name are required' });
        }

        const parsedMilestones = parseMilestonesInput(milestones);
        const resolvedMode = (mode === 'milestones' || parsedMilestones.length > 0) ? 'milestones' : 'single';

        let resolvedEventCode = (eventCode || '').trim();
        if (resolvedMode === 'milestones') {
            if (parsedMilestones.length === 0) {
                return res.status(400).json({ success: false, message: 'At least one milestone with count and event code is required' });
            }
            if (!resolvedEventCode && parsedMilestones.length > 0) {
                resolvedEventCode = parsedMilestones[0].eventCode;
            }
        } else {
            if (!resolvedEventCode) {
                return res.status(400).json({ success: false, message: 'TrackMyUser Event Code is required' });
            }
        }

        const { count, milestones: parsedTriggerMilestones } = parseTriggerCounts(triggerCount);
        const config = await getOrCreateConfig();
        config.events.push({
            screenName: screenName.trim().toLowerCase(),
            actionName: actionName.trim().toLowerCase(),
            eventCode: resolvedEventCode,
            isEnabled: isEnabled !== false && isEnabled !== 'false',
            mode: resolvedMode,
            triggerCount: count,
            milestones: parsedMilestones,
            triggerMilestones: parsedMilestones.length > 0 ? parsedMilestones.map(m => m.count) : parsedTriggerMilestones,
            triggerType: triggerType === 'once' ? 'once' : 'every',
            description: description ? description.trim() : ''
        });

        await config.save();
        await invalidateTrackMyUserCache();

        res.json({ success: true, message: 'Screen event added successfully', events: config.events });
    } catch (err) {
        console.error('❌ Error adding TrackMyUser event:', err);
        res.status(500).json({ success: false, message: 'Failed to add event' });
    }
});

// Edit Screen Event Mapping
adminRouter.post('/trackmyuser/events/edit', adminAuth, async (req, res) => {
    try {
        const { id, screenName, actionName, eventCode, isEnabled, description, triggerCount, triggerType, mode, milestones } = req.body;
        if (!id) {
            return res.status(400).json({ success: false, message: 'Event ID is required' });
        }

        const config = await getOrCreateConfig();
        const event = config.events.id(id);
        if (!event) {
            return res.status(404).json({ success: false, message: 'Event mapping not found' });
        }

        if (screenName) event.screenName = screenName.trim().toLowerCase();
        if (actionName) event.actionName = actionName.trim().toLowerCase();

        let parsedMilestones = undefined;
        if (milestones !== undefined) {
            parsedMilestones = parseMilestonesInput(milestones);
            event.milestones = parsedMilestones;
            if (parsedMilestones.length > 0) {
                event.triggerMilestones = parsedMilestones.map(m => m.count);
            }
        }

        if (mode !== undefined) {
            event.mode = mode;
        } else if (parsedMilestones && parsedMilestones.length > 0) {
            event.mode = 'milestones';
        }

        if (eventCode !== undefined) {
            event.eventCode = eventCode.trim();
        } else if (event.mode === 'milestones' && (!event.eventCode || event.eventCode.length === 0) && event.milestones?.length > 0) {
            event.eventCode = event.milestones[0].eventCode;
        }

        if (isEnabled !== undefined) event.isEnabled = isEnabled === true || isEnabled === 'true' || isEnabled === 'on';
        if (triggerCount !== undefined) {
            const { count, milestones: parsedTriggerMilestones } = parseTriggerCounts(triggerCount);
            event.triggerCount = count;
            if (event.mode === 'single' || !event.milestones || event.milestones.length === 0) {
                event.triggerMilestones = parsedTriggerMilestones;
            }
        }
        if (triggerType !== undefined) event.triggerType = triggerType === 'once' ? 'once' : 'every';
        if (description !== undefined) event.description = description.trim();
        event.updatedAt = new Date();

        await config.save();
        await invalidateTrackMyUserCache();

        res.json({ success: true, message: 'Screen event updated successfully', event });
    } catch (err) {
        console.error('❌ Error updating TrackMyUser event:', err);
        res.status(500).json({ success: false, message: 'Failed to update event' });
    }
});

// Toggle Event Status (Active / Inactive)
adminRouter.post('/trackmyuser/events/toggle/:id', adminAuth, async (req, res) => {
    try {
        const { id } = req.params;
        const config = await getOrCreateConfig();
        const event = config.events.id(id);
        if (!event) {
            return res.status(404).json({ success: false, message: 'Event mapping not found' });
        }

        event.isEnabled = !event.isEnabled;
        event.updatedAt = new Date();
        await config.save();
        await invalidateTrackMyUserCache();

        res.json({ success: true, isEnabled: event.isEnabled, message: `Event ${event.isEnabled ? 'activated' : 'disabled'}` });
    } catch (err) {
        console.error('❌ Error toggling TrackMyUser event:', err);
        res.status(500).json({ success: false, message: 'Failed to toggle event' });
    }
});

// Delete Screen Event Mapping
adminRouter.post('/trackmyuser/events/delete/:id', adminAuth, async (req, res) => {
    try {
        const { id } = req.params;
        const config = await getOrCreateConfig();
        config.events.pull(id);

        await config.save();
        await invalidateTrackMyUserCache();

        res.json({ success: true, message: 'Screen event removed successfully' });
    } catch (err) {
        console.error('❌ Error deleting TrackMyUser event:', err);
        res.status(500).json({ success: false, message: 'Failed to delete event' });
    }
});

// View Event Stats & User Logs (with Date, Status & Search Filters)
adminRouter.get('/trackmyuser/events/logs', adminAuth, async (req, res) => {
    try {
        await connectMongo();
        const {
            screenName = '',
            actionName = '',
            eventCodes = '',
            status = 'all',
            source = 'all',
            startDate = '',
            endDate = '',
            search = '',
        } = req.query;

        const baseQuery = {};
        if (screenName) baseQuery.screenName = String(screenName).trim().toLowerCase();
        if (actionName) baseQuery.actionName = String(actionName).trim().toLowerCase();

        const codeList = String(eventCodes || '')
            .split(',')
            .map(c => c.trim())
            .filter(Boolean);
        if (codeList.length > 0 && !screenName && !actionName) {
            baseQuery.eventCode = { $in: codeList };
        }

        if (startDate || endDate) {
            baseQuery.createdAt = {};
            if (startDate) {
                const start = new Date(`${startDate}T00:00:00.000+05:30`);
                if (!isNaN(start.getTime())) baseQuery.createdAt.$gte = start;
            }
            if (endDate) {
                const end = new Date(`${endDate}T23:59:59.999+05:30`);
                if (!isNaN(end.getTime())) baseQuery.createdAt.$lte = end;
            }
            if (Object.keys(baseQuery.createdAt).length === 0) delete baseQuery.createdAt;
        }

        const cleanSearch = String(search || '').trim();
        if (cleanSearch) {
            const rx = new RegExp(cleanSearch.replace(/[.*+?^${}()|[\]\\]/g, '\\$&'), 'i');
            const matchedUsers = await User.find({
                $or: [
                    { email: rx },
                    { name: rx },
                    { displayName: rx },
                    { userId: rx },
                ],
            }).select('userId').limit(200).lean();
            const matchedUserIds = matchedUsers.map(u => u.userId).filter(Boolean);

            const orConditions = [
                { userId: rx },
                { eventCode: rx },
                { errorMessage: rx },
            ];
            if (matchedUserIds.length > 0) {
                orConditions.push({ userId: { $in: matchedUserIds } });
            }
            baseQuery.$or = orConditions;
        }

        const listQuery = { ...baseQuery };
        if (status === 'success' || status === 'failed') {
            listQuery.status = status;
        }

        const rawLogs = await TrackMyUserEventLog.find(listQuery)
            .sort({ createdAt: -1 })
            .limit(500)
            .lean();

        const userIds = [...new Set(rawLogs.map(l => l.userId).filter(Boolean))];
        const users = userIds.length > 0
            ? await User.find({ userId: { $in: userIds } }).select('userId name displayName email installReferrer acquisitionSource').lean()
            : [];
        const userMap = new Map(users.map(u => [u.userId, u]));

        let tmuCount = 0;
        let organicCount = 0;
        let successCount = 0;
        let failedCount = 0;

        const allEnriched = rawLogs.map(l => {
            const u = userMap.get(l.userId) || {};
            const isTmu = /tr_tranid/i.test(String(u.installReferrer || '')) ||
                String(u.acquisitionSource || '').toLowerCase() === 'trackmyuser';
            const userSource = isTmu ? 'tmu' : 'organic';
            if (isTmu) tmuCount++;
            else organicCount++;
            if (l.status === 'failed') failedCount++;
            else successCount++;

            return {
                ...l,
                userName: u.displayName || u.name || '',
                userEmail: u.email || '',
                userSource,
            };
        });

        const filteredLogs = (source === 'tmu' || source === 'organic')
            ? allEnriched.filter(l => l.userSource === source)
            : allEnriched;

        res.json({
            success: true,
            summary: {
                total: allEnriched.length,
                success: successCount,
                failed: failedCount,
                tmu: tmuCount,
                organic: organicCount,
            },
            logs: filteredLogs.slice(0, 200),
        });
    } catch (err) {
        console.error('❌ Error fetching TrackMyUser event logs:', err);
        res.status(500).json({ success: false, message: 'Failed to load event logs' });
    }
});

// App Endpoint to record TrackMyUser event execution (Success / Failed)
apiRouter.post('/log-event', cryptoMiddleware, async (req, res) => {
    try {
        await connectMongo();
        const body = req.body || {};
        const eventCode = String(body.eventCode || '').trim();
        if (!eventCode) {
            return res.status(400).json({ success: false, message: 'eventCode is required' });
        }

        await TrackMyUserEventLog.create({
            userId: String(body.userId || '').trim(),
            screenName: String(body.screenName || '').trim().toLowerCase(),
            actionName: String(body.actionName || '').trim().toLowerCase(),
            eventCode,
            status: body.status === 'failed' ? 'failed' : 'success',
            errorMessage: String(body.errorMessage || '').trim(),
            revenue: body.revenue !== undefined && body.revenue !== null ? Number(body.revenue) : null,
        });

        res.json({ success: true });
    } catch (err) {
        res.status(500).json({ success: false });
    }
});

// -------------------------------------------------------------
// 2. APP API ROUTES
// -------------------------------------------------------------

// Standalone endpoint for App to fetch dynamic TrackMyUser config (Encrypted POST)
apiRouter.post('/config', cryptoMiddleware, async (req, res) => {
    try {
        if (!req.rawPayload) {
            return res.status(400).json({ success: false, message: 'Encryption required' });
        }

        const cached = await cacheService.get(CACHE_KEY);
        if (cached) {
            return res.json({ success: true, ...cached });
        }

        const config = await getOrCreateConfig();
        const responseData = {
            sdkKey: config.sdkKey || '',
            isEnabled: Boolean(config.isEnabled),
            events: (config.events || []).map(e => ({
                id: e._id,
                screenName: e.screenName,
                actionName: e.actionName,
                eventCode: e.eventCode || '',
                isEnabled: e.isEnabled,
                mode: e.mode || ((e.milestones && e.milestones.length > 0) ? 'milestones' : 'single'),
                triggerCount: e.triggerCount || 1,
                milestones: (e.milestones || []).map(m => ({ count: Number(m.count), eventCode: String(m.eventCode || '').trim() })),
                triggerMilestones: (e.milestones && e.milestones.length > 0) ? e.milestones.map(m => m.count) : (e.triggerMilestones || [e.triggerCount || 1]),
                triggerType: e.triggerType || 'every',
                description: e.description
            }))
        };

        // Cache for 60 seconds (1 minute) for quick reflection of admin updates
        await cacheService.set(CACHE_KEY, responseData, 60);

        return res.json({ success: true, ...responseData });
    } catch (err) {
        console.error('❌ Error fetching TrackMyUser API config:', err);
        return res.status(500).json({ success: false, message: 'Failed to load config' });
    }
});

// Reject direct GET requests without encryption
apiRouter.get('/config', (req, res) => {
    return res.status(400).json({ success: false, message: 'Encryption required' });
});

module.exports = {
    adminRouter,
    apiRouter,
    getOrCreateConfig
};
