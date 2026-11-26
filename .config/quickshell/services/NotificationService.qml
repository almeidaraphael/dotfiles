pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Notifications

QtObject {
    id: root

    property var  notifications: []
    property bool doNotDisturb:  false

    // DesktopEntries (Quickshell's built-in .desktop scanner, used by
    // NotificationContent.qml to resolve desktopEntry/appName to a real
    // icon) is itself a lazily-instantiated singleton - its async directory
    // scan doesn't start until something reads a property on it via a real
    // binding, not merely a function-body reference (same gotcha as
    // ClipboardService, see AppLauncher.qml's _clipboardWarmup). Without
    // this, the first notifications right after shell startup could race
    // the scan and miss a resolvable icon.
    property int _desktopEntriesWarmup: DesktopEntries.applications.values.length

    signal notificationAdded(var notification)
    signal notificationClosed(int id)

    property var _server: NotificationServer {
        keepOnReload: true

        actionsSupported: true
        bodyMarkupSupported: true
        bodyHyperlinksSupported: true
        bodyImagesSupported: true
        imageSupported: true
        persistenceSupported: true
        actionIconsSupported: true

        onNotification: function(notif) {
            notif.tracked = true

            var actions = []
            for (var i = 0; i < notif.actions.length; i++)
                actions.push({ identifier: notif.actions[i].identifier, text: notif.actions[i].text })

            var entry = {
                id:             notif.id,
                appName:        notif.appName,
                summary:        notif.summary,
                body:           notif.body,
                icon:           notif.appIcon,
                image:          notif.image,
                urgency:        notif.urgency,
                expireTimeout:  notif.expireTimeout,
                actions:        actions,
                hasActionIcons: notif.hasActionIcons,
                resident:       notif.resident,
                transient:      notif.transient,
                desktopEntry:   notif.desktopEntry,
                timestamp:      new Date(),
                seen:           false
            }
            var list = root.notifications.slice()
            list.unshift(entry)
            if (list.length > 100) list.length = 100
            root.notifications = list
            root.notificationAdded(entry)

            notif.closed.connect(function(reason) {
                root.dismiss(entry.id)
            })
        }
    }

    // Entries stay in the toast Repeater model after the server destroys the
    // Notification, so they carry plain data only; live objects are looked up
    // here at the moment of use.
    function _liveNotification(id) {
        var live = _server.trackedNotifications.values
        for (var i = 0; i < live.length; i++)
            if (live[i].id === id) return live[i]
        return null
    }

    function _untrack(id) {
        var n = _liveNotification(id)
        if (n) n.tracked = false
    }

    function invokeAction(id, identifier) {
        var n = _liveNotification(id)
        if (!n) return
        for (var i = 0; i < n.actions.length; i++) {
            if (n.actions[i].identifier === identifier) {
                n.actions[i].invoke()
                return
            }
        }
    }

    property int _transientId: -1

    function notifyTransient(data) {
        var entry = {
            id:        _transientId--,
            appName:   data.appName,
            summary:   data.summary,
            body:      data.body || "",
            icon:      data.icon || "",
            urgency:   data.urgency !== undefined ? data.urgency : 1,
            timestamp: new Date()
        }
        root.notificationAdded(entry)
    }

    function dismiss(id) {
        var known = notifications.some(function(n) { return n.id === id })
        notifications = notifications.filter(function(n) { return n.id !== id })
        // Untracking re-emits closed, which re-enters here; only the call that
        // still knows the entry may untrack, or the two recurse forever.
        if (known) _untrack(id)
        notificationClosed(id)
    }

    // Collapsed duplicates and whole app groups in the center dismiss as one.
    function dismissMany(ids) {
        var drop = {}
        ids.forEach(function(id) { drop[id] = true })
        var removed = notifications.filter(function(n) { return drop[n.id] })
        notifications = notifications.filter(function(n) { return !drop[n.id] })
        removed.forEach(function(n) {
            _untrack(n.id)
            notificationClosed(n.id)
        })
    }

    function dismissAll() {
        var removed = notifications
        notifications = []
        removed.forEach(function(n) { _untrack(n.id) })
    }

    function markAllSeen() {
        var list = root.notifications.map(function(n) {
            if (n.seen) return n
            var copy = Object.assign({}, n)
            copy.seen = true
            return copy
        })
        root.notifications = list
    }
}
