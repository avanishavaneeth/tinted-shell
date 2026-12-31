.pragma library
// A small calculator parser. No eval(): only numbers, operators, brackets and the names below.
var FN = { sqrt: Math.sqrt, sin: Math.sin, cos: Math.cos, tan: Math.tan, log: Math.log10 || null,
           ln: Math.log, abs: Math.abs, round: Math.round, floor: Math.floor, ceil: Math.ceil }
if (!FN.log) FN.log = function (x) { return Math.log(x) / Math.LN10 }
var CONST = { pi: Math.PI, e: Math.E }

function looksLikeMath(s) {
    return /^[\d\s.+\-*\/^%()×÷−]+$/.test(s) && /\d\s*[+\-*\/^%×÷−]\s*[\d(.\-]/.test(s)
}

// Returns a number, or null when the text is not a complete expression.
function evaluate(text) {
    var s = String(text).replace(/×/g, "*").replace(/÷/g, "/").replace(/−/g, "-").replace(/\s+/g, "").toLowerCase()
    var i = 0
    function eat(c) { if (s.charAt(i) === c) { i++; return true } return false }
    function sum() {
        var v = product()
        for (;;) {
            if (eat("+")) v += product()
            else if (eat("-")) v -= product()
            else return v
        }
    }
    function product() {
        var v = unary()
        for (;;) {
            if (eat("*")) v *= unary()
            else if (eat("/")) v /= unary()
            else if (eat("%")) v %= unary()
            else return v
        }
    }
    function unary() { if (eat("-")) return -unary(); if (eat("+")) return unary(); return power() }
    function power() { var v = atom(); return eat("^") ? Math.pow(v, unary()) : v }
    function atom() {
        if (eat("(")) { var v = sum(); if (!eat(")")) throw 0; return v }
        var m = /^(\d+\.?\d*|\.\d+)/.exec(s.slice(i))
        if (m) { i += m[0].length; return parseFloat(m[0]) }
        m = /^[a-z]+/.exec(s.slice(i))
        if (m) {
            i += m[0].length
            if (CONST.hasOwnProperty(m[0])) return CONST[m[0]]
            if (FN.hasOwnProperty(m[0]) && s.charAt(i) === "(") return FN[m[0]](atom())
        }
        throw 0
    }
    try {
        var r = sum()
        if (i !== s.length || !isFinite(r)) return null
        return parseFloat(r.toPrecision(12))
    } catch (err) { return null }
}
