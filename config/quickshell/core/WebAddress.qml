pragma Singleton
// Decides whether typed or pasted text is a website address.
import Quickshell
import QtQuick

Singleton {
    // returns a full URL, or "" if the text should be searched instead
    function url(text) {
        const t = String(text || "").trim()
        if (t === "" || /\s/.test(t)) return ""
        if (/^https?:\/\/\S+$/i.test(t)) return t
        if (/^(localhost|\d{1,3}(\.\d{1,3}){3})(:\d+)?([\/?#].*)?$/i.test(t)) return "http://" + t
        if (!/^[^\/?#:@.]+(\.[^\/?#:@.]+)*\.([a-z]{2,}|xn--[a-z0-9-]+)(:\d+)?([\/?#].*)?$/i.test(t)) return ""
        if (/^[^\/]+\.(txt|md|py|rs|lua|qml|json|pdf|docx?|png|jpe?g|sh|conf|zip)$/i.test(t)) return ""   // a file name
        return "https://" + t
    }
}
