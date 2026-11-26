.pragma library

// Arithmetic for the calculator provider: a small recursive-descent parser
// rather than eval(), so typed text can never run as code.

var FUNCTIONS = {
  sqrt: Math.sqrt, abs: Math.abs, round: Math.round, floor: Math.floor, ceil: Math.ceil,
  sin: Math.sin, cos: Math.cos, tan: Math.tan, asin: Math.asin, acos: Math.acos, atan: Math.atan,
  ln: Math.log, log: function(x) { return Math.log(x) / Math.LN10 }, exp: Math.exp
}
var CONSTANTS = { pi: Math.PI, e: Math.E, tau: Math.PI * 2 }

function tokenize(text) {
  var tokens = []
  var s = String(text).replace(/,/g, "").replace(/×/g, "*").replace(/÷/g, "/")
  var i = 0
  while (i < s.length) {
    var c = s.charAt(i)
    if (/\s/.test(c)) { i++; continue }
    var num = /^(\d+\.?\d*|\.\d+)(e[+-]?\d+)?/i.exec(s.substring(i))
    if (num) { tokens.push({ t: "n", v: parseFloat(num[0]) }); i += num[0].length; continue }
    var name = /^[a-z]+/i.exec(s.substring(i))
    if (name) { tokens.push({ t: "id", v: name[0].toLowerCase() }); i += name[0].length; continue }
    if ("+-*/%^()".indexOf(c) >= 0) {
      if (c === "*" && s.charAt(i + 1) === "*") { tokens.push({ t: "op", v: "^" }); i += 2; continue }
      tokens.push({ t: "op", v: c }); i++; continue
    }
    throw new Error("bad character")
  }
  return tokens
}

function evaluate(text) {
  var tokens = tokenize(text)
  var pos = 0
  function peek() { return tokens[pos] }
  function take(v) {
    var tok = tokens[pos]
    if (tok && tok.t === "op" && tok.v === v) { pos++; return true }
    return false
  }
  function expr() {
    var v = term()
    while (true) {
      if (take("+")) v += term()
      else if (take("-")) v -= term()
      else return v
    }
  }
  function term() {
    var v = unary()
    while (true) {
      if (take("*")) v *= unary()
      else if (take("/")) v /= unary()
      else if (take("%")) v %= unary()
      else {
        // Implicit multiplication: 2pi, 3(4+1)
        var tok = peek()
        if (tok && (tok.t === "n" || tok.t === "id" || (tok.t === "op" && tok.v === "("))) v *= unary()
        else return v
      }
    }
  }
  function unary() {
    if (take("-")) return -unary()
    if (take("+")) return unary()
    return power()
  }
  function power() {
    var base = atom()
    if (take("^")) return Math.pow(base, unary())
    return base
  }
  function atom() {
    var tok = tokens[pos++]
    if (!tok) throw new Error("unexpected end")
    if (tok.t === "n") return tok.v
    if (tok.t === "op" && tok.v === "(") {
      var v = expr()
      if (!take(")")) throw new Error("missing )")
      return v
    }
    if (tok.t === "id") {
      if (CONSTANTS.hasOwnProperty(tok.v)) return CONSTANTS[tok.v]
      if (FUNCTIONS.hasOwnProperty(tok.v)) {
        if (!take("(")) throw new Error("missing (")
        var arg = expr()
        if (!take(")")) throw new Error("missing )")
        return FUNCTIONS[tok.v](arg)
      }
    }
    throw new Error("unexpected token")
  }
  var result = expr()
  if (pos !== tokens.length) throw new Error("trailing input")
  return result
}

// A query that looks like arithmetic without the "=" prefix: digits and at
// least one operator or function, nothing else.
function looksLikeMath(text) {
  var s = String(text || "").trim()
  if (!/\d/.test(s) && !/\b(pi|tau)\b/i.test(s)) return false
  if (!/^[\d\s.,+\-*/%^()×÷a-z]+$/i.test(s)) return false
  var names = s.match(/[a-z]+/gi) || []
  for (var i = 0; i < names.length; i++) {
    var n = names[i].toLowerCase()
    if (!FUNCTIONS.hasOwnProperty(n) && !CONSTANTS.hasOwnProperty(n) && n !== "e") return false
  }
  return /[+\-*/%^×÷(]/.test(s.replace(/^-/, "")) || names.length > 0
}

function formatNumber(v) {
  if (!isFinite(v)) return String(v)
  if (Math.abs(v) >= 1e15 || (Math.abs(v) < 1e-6 && v !== 0)) return v.toExponential(6).replace(/\.?0+e/, "e")
  var rounded = Math.round(v * 1e10) / 1e10
  var parts = String(rounded).split(".")
  parts[0] = parts[0].replace(/\B(?=(\d{3})+(?!\d))/g, ",")
  return parts.join(".")
}

// Returns { ok, value, display } or { ok: false }.
function calculate(text) {
  try {
    var v = evaluate(text)
    if (typeof v !== "number" || isNaN(v)) return { ok: false }
    var plain = isFinite(v) ? String(Math.round(v * 1e10) / 1e10) : String(v)
    return { ok: true, value: plain, display: formatNumber(v) }
  } catch (e) {
    return { ok: false }
  }
}
