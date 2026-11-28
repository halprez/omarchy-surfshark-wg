.pragma library

// Surfshark server labels look like "es-mad" or "us-nyc": country code, then
// a city code. Surfshark writes the United Kingdom as "uk".

var COUNTRIES = {
  ad: ["Andorra", "Andorra"], ae: ["United Arab Emirates", "Emiratos Árabes"], al: ["Albania", "Albania"],
  am: ["Armenia", "Armenia"], ar: ["Argentina", "Argentina"], at: ["Austria", "Austria"],
  au: ["Australia", "Australia"], az: ["Azerbaijan", "Azerbaiyán"], ba: ["Bosnia", "Bosnia"],
  be: ["Belgium", "Bélgica"], bg: ["Bulgaria", "Bulgaria"], br: ["Brazil", "Brasil"],
  ca: ["Canada", "Canadá"], ch: ["Switzerland", "Suiza"], cl: ["Chile", "Chile"],
  co: ["Colombia", "Colombia"], cr: ["Costa Rica", "Costa Rica"], cy: ["Cyprus", "Chipre"],
  cz: ["Czechia", "Chequia"], de: ["Germany", "Alemania"], dk: ["Denmark", "Dinamarca"],
  ee: ["Estonia", "Estonia"], eg: ["Egypt", "Egipto"], es: ["Spain", "España"],
  fi: ["Finland", "Finlandia"], fr: ["France", "Francia"], gb: ["United Kingdom", "Reino Unido"],
  ge: ["Georgia", "Georgia"], gr: ["Greece", "Grecia"], hk: ["Hong Kong", "Hong Kong"],
  hr: ["Croatia", "Croacia"], hu: ["Hungary", "Hungría"], id: ["Indonesia", "Indonesia"],
  ie: ["Ireland", "Irlanda"], il: ["Israel", "Israel"], in: ["India", "India"],
  is: ["Iceland", "Islandia"], it: ["Italy", "Italia"], jp: ["Japan", "Japón"],
  kr: ["South Korea", "Corea del Sur"], kz: ["Kazakhstan", "Kazajistán"], lt: ["Lithuania", "Lituania"],
  lu: ["Luxembourg", "Luxemburgo"], lv: ["Latvia", "Letonia"], ma: ["Morocco", "Marruecos"],
  md: ["Moldova", "Moldavia"], me: ["Montenegro", "Montenegro"], mk: ["North Macedonia", "Macedonia del Norte"],
  mt: ["Malta", "Malta"], mx: ["Mexico", "México"], my: ["Malaysia", "Malasia"],
  ng: ["Nigeria", "Nigeria"], nl: ["Netherlands", "Países Bajos"], no: ["Norway", "Noruega"],
  nz: ["New Zealand", "Nueva Zelanda"], pe: ["Peru", "Perú"], ph: ["Philippines", "Filipinas"],
  pl: ["Poland", "Polonia"], pt: ["Portugal", "Portugal"], ro: ["Romania", "Rumanía"],
  rs: ["Serbia", "Serbia"], se: ["Sweden", "Suecia"], sg: ["Singapore", "Singapur"],
  si: ["Slovenia", "Eslovenia"], sk: ["Slovakia", "Eslovaquia"], th: ["Thailand", "Tailandia"],
  tr: ["Turkey", "Turquía"], tw: ["Taiwan", "Taiwán"], ua: ["Ukraine", "Ucrania"],
  us: ["United States", "Estados Unidos"], uy: ["Uruguay", "Uruguay"], vn: ["Vietnam", "Vietnam"],
  za: ["South Africa", "Sudáfrica"]
}

function countryCode(label) {
  var cc = String(label || "").split("-")[0].toLowerCase()
  if (cc === "uk") cc = "gb"
  return /^[a-z]{2}$/.test(cc) ? cc : ""
}

function cityCode(label) {
  var parts = String(label || "").split("-")
  return parts.length > 1 ? parts.slice(1).join("-").toUpperCase() : ""
}

function flag(label) {
  var cc = countryCode(label)
  if (cc === "") return "🌐"
  return String.fromCodePoint(0x1F1E6 + cc.charCodeAt(0) - 97, 0x1F1E6 + cc.charCodeAt(1) - 97)
}

function countryName(label, language) {
  var cc = countryCode(label)
  var entry = COUNTRIES[cc]
  if (!entry) return cc !== "" ? cc.toUpperCase() : String(label || "")
  return String(language || "").indexOf("es") === 0 ? entry[1] : entry[0]
}

function bytes(n, fmt) {
  var v = Number(n) || 0
  var units = ["B", "KB", "MB", "GB", "TB"]
  var i = 0
  while (v >= 1024 && i < units.length - 1) { v /= 1024; i++ }
  var decimals = i === 0 || v >= 100 ? 0 : 1
  return (fmt ? fmt(v, decimals) : v.toFixed(decimals)) + " " + units[i]
}

function rate(bytesPerSec, fmt) {
  return bytes(bytesPerSec, fmt) + "/s"
}

function duration(seconds) {
  var s = Math.max(0, Math.floor(Number(seconds) || 0))
  var d = Math.floor(s / 86400)
  var h = Math.floor((s % 86400) / 3600)
  var m = Math.floor((s % 3600) / 60)
  var sec = s % 60
  function pad(x) { return x < 10 ? "0" + x : String(x) }
  if (d > 0) return d + "d " + h + "h"
  if (h > 0) return h + ":" + pad(m) + ":" + pad(sec)
  return m + ":" + pad(sec)
}
