.pragma library

// The picker thumbnail is the original filename with one extra .jpg suffix.
// Normalize paths from file URLs and state files before comparing them.
function normalizePath(path) {
    var p = String(path || "").trim()
    if (p.indexOf("file://") === 0) p = p.slice(7)
    try { p = decodeURIComponent(p) } catch (e) {}
    return p.replace(/\/+$/, "")
}

function baseName(path) {
    var p = normalizePath(path)
    return p.slice(p.lastIndexOf("/") + 1)
}

function matches(currentPath, candidatePath) {
    var current = normalizePath(currentPath)
    var candidate = normalizePath(candidatePath)
    if (!current || !candidate) return false
    if (current === candidate) return true
    // Backends may report the same file through a symlink/canonical path.
    // Picker items are all in one folder, so basename matching is a safe fallback.
    return baseName(current) === baseName(candidate)
}
// The in-flight picker request is authoritative while a transition runs.
// After that, prefer the path written by wallpaper-next.sh to state/current:
// this is the exact source image the user selected. Backend queries are useful
// for changes made outside that script, but may lag during a transition or
// expose a temporary generated frame, so they are a fallback, not the primary
// source when the project's own current marker is available.
function resolveActivePath(pendingPath, backendPath, transitionPath, lastAppliedPath, syncedPath) {
    var pending = normalizePath(pendingPath)
    var transition = normalizePath(transitionPath)
    var lastApplied = normalizePath(lastAppliedPath)
    var backend = normalizePath(backendPath)
    var synced = normalizePath(syncedPath)
    return pending || transition || backend || lastApplied || synced
}

// Resolve to the first known source that actually belongs to this picker's
// wallpaper collection. Priority follows the project's real apply contract:
// pending picker request, wallpaper-next.sh state/current, live backend query,
// durable picker-last, then lock-screen sync cache. This prevents a stale
// backend frame from overriding the path the user's script just committed,
// while still allowing external changes if the current marker is absent.
// Keep a pending picker choice first even before FolderListModel has loaded it.
function resolveAvailablePath(pendingPath, backendPath, transitionPath, lastAppliedPath, syncedPath, candidatePaths) {
    var pending = normalizePath(pendingPath)
    if (pending) return pending
    var sources = [transitionPath, backendPath, lastAppliedPath, syncedPath]
    var first = ""
    var candidates = candidatePaths || []
    for (var i = 0; i < sources.length; i++) {
        var source = normalizePath(sources[i])
        if (!source) continue
        if (!first) first = source
        if (findSelectionIndex(source, candidates) >= 0) return source
    }
    return first
}

// Return -1 when the active image is not present yet. Never silently restore
// index 0 for a non-empty active path: FolderListModel can still be refreshing,
// and a premature fallback would permanently consume the pending restore.
function findSelectionIndex(activePath, candidatePaths) {
    var active = normalizePath(activePath)
    var candidates = candidatePaths || []
    if (!active) return candidates.length > 0 ? 0 : -1
    for (var i = 0; i < candidates.length; i++) {
        if (matches(active, candidates[i])) return i
    }
    return -1
}
