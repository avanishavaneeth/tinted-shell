.pragma library
// Updates a ListModel in place from a fresh scan, so rows keep their state (an open drawer,
// a half-typed password) and only move when something really changed.

function normal(item, kind, label) {
    return {
        key: String(item.key), name: String(item.name || ""), label: label,
        kind: kind, icon: String(item.icon || ""),
        level: Number(item.level || 0), band: String(item.band || ""),
        secure: !!item.secure, enterprise: !!item.enterprise, wep: !!item.wep,
        known: !!item.known, connected: !!item.connected, autoconnect: !!item.autoconnect,
        battery: item.battery === undefined ? -1 : Number(item.battery)
    }
}

function indexOf(model, key, from) {
    for (var i = from || 0; i < model.count; i++)
        if (model.get(i).key === key) return i
    return -1
}

// freeze: do not reorder (the pointer is over the list, or a drawer is open)
// keep:   key of a row that must survive even if this scan missed it
function sync(model, items, kind, aliasFor, freeze, keep) {
    var wanted = {}
    for (var i = 0; i < items.length; i++) wanted[items[i].key] = true
    for (var r = model.count - 1; r >= 0; r--) {
        var k = model.get(r).key
        if (!wanted[k] && k !== keep) model.remove(r)
    }
    for (var j = 0; j < items.length; j++) {
        var row = normal(items[j], kind, aliasFor(items[j]))
        var at = indexOf(model, row.key)
        if (at < 0) {
            model.insert(freeze ? model.count : Math.min(j, model.count), row)
            continue
        }
        for (var p in row)
            if (model.get(at)[p] !== row[p]) model.setProperty(at, p, row[p])
        // a row that just connected always rises to the top
        if ((!freeze || row.connected) && j < model.count && at !== j) model.move(at, j, 1)
    }
}
