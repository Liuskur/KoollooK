.pragma library
// Display names for Sun/Moon/planets. Keys stay English for astronomy.js.
// Language codes are ISO 639-1. Country map is ISO 3166-1 alpha-2 → language.

var NAMES = {
    en: { Sun: "Sun", Moon: "Moon", Mercury: "Mercury", Venus: "Venus", Mars: "Mars", Jupiter: "Jupiter", Saturn: "Saturn", Uranus: "Uranus", Neptune: "Neptune" },
    et: { Sun: "Päike", Moon: "Kuu", Mercury: "Merkuur", Venus: "Veenus", Mars: "Marss", Jupiter: "Jupiter", Saturn: "Saturn", Uranus: "Uraan", Neptune: "Neptuun" },
    fi: { Sun: "Aurinko", Moon: "Kuu", Mercury: "Merkurius", Venus: "Venus", Mars: "Mars", Jupiter: "Jupiter", Saturn: "Saturnus", Uranus: "Uranus", Neptune: "Neptunus" },
    sv: { Sun: "Solen", Moon: "Månen", Mercury: "Merkurius", Venus: "Venus", Mars: "Mars", Jupiter: "Jupiter", Saturn: "Saturnus", Uranus: "Uranus", Neptune: "Neptunus" },
    nb: { Sun: "Solen", Moon: "Månen", Mercury: "Merkur", Venus: "Venus", Mars: "Mars", Jupiter: "Jupiter", Saturn: "Saturn", Uranus: "Uranus", Neptune: "Neptun" },
    da: { Sun: "Solen", Moon: "Månen", Mercury: "Merkur", Venus: "Venus", Mars: "Mars", Jupiter: "Jupiter", Saturn: "Saturn", Uranus: "Uranus", Neptune: "Neptun" },
    de: { Sun: "Sonne", Moon: "Mond", Mercury: "Merkur", Venus: "Venus", Mars: "Mars", Jupiter: "Jupiter", Saturn: "Saturn", Uranus: "Uranus", Neptune: "Neptun" },
    nl: { Sun: "Zon", Moon: "Maan", Mercury: "Mercurius", Venus: "Venus", Mars: "Mars", Jupiter: "Jupiter", Saturn: "Saturnus", Uranus: "Uranus", Neptune: "Neptunus" },
    fr: { Sun: "Soleil", Moon: "Lune", Mercury: "Mercure", Venus: "Vénus", Mars: "Mars", Jupiter: "Jupiter", Saturn: "Saturne", Uranus: "Uranus", Neptune: "Neptune" },
    es: { Sun: "Sol", Moon: "Luna", Mercury: "Mercurio", Venus: "Venus", Mars: "Marte", Jupiter: "Júpiter", Saturn: "Saturno", Uranus: "Urano", Neptune: "Neptuno" },
    it: { Sun: "Sole", Moon: "Luna", Mercury: "Mercurio", Venus: "Venere", Mars: "Marte", Jupiter: "Giove", Saturn: "Saturno", Uranus: "Urano", Neptune: "Nettuno" },
    pt: { Sun: "Sol", Moon: "Lua", Mercury: "Mercúrio", Venus: "Vénus", Mars: "Marte", Jupiter: "Júpiter", Saturn: "Saturno", Uranus: "Urano", Neptune: "Neptuno" },
    pl: { Sun: "Słońce", Moon: "Księżyc", Mercury: "Merkury", Venus: "Wenus", Mars: "Mars", Jupiter: "Jowisz", Saturn: "Saturn", Uranus: "Uran", Neptune: "Neptun" },
    cs: { Sun: "Slunce", Moon: "Měsíc", Mercury: "Merkur", Venus: "Venuše", Mars: "Mars", Jupiter: "Jupiter", Saturn: "Saturn", Uranus: "Uran", Neptune: "Neptun" },
    sk: { Sun: "Slnko", Moon: "Mesiac", Mercury: "Merkúr", Venus: "Venuša", Mars: "Mars", Jupiter: "Jupiter", Saturn: "Saturn", Uranus: "Urán", Neptune: "Neptún" },
    hu: { Sun: "Nap", Moon: "Hold", Mercury: "Merkúr", Venus: "Vénusz", Mars: "Mars", Jupiter: "Jupiter", Saturn: "Szaturnusz", Uranus: "Uránusz", Neptune: "Neptunusz" },
    ru: { Sun: "Солнце", Moon: "Луна", Mercury: "Меркурий", Venus: "Венера", Mars: "Марс", Jupiter: "Юпитер", Saturn: "Сатурн", Uranus: "Уран", Neptune: "Нептун" },
    uk: { Sun: "Сонце", Moon: "Місяць", Mercury: "Меркурій", Venus: "Венера", Mars: "Марс", Jupiter: "Юпітер", Saturn: "Сатурн", Uranus: "Уран", Neptune: "Нептун" },
    lv: { Sun: "Saule", Moon: "Mēness", Mercury: "Merkurs", Venus: "Venēra", Mars: "Marss", Jupiter: "Jupiters", Saturn: "Saturns", Uranus: "Urāns", Neptune: "Neptūns" },
    lt: { Sun: "Saulė", Moon: "Mėnulis", Mercury: "Merkurijus", Venus: "Venera", Mars: "Marsas", Jupiter: "Jupiteris", Saturn: "Saturnas", Uranus: "Uranas", Neptune: "Neptūnas" },
    el: { Sun: "Ήλιος", Moon: "Σελήνη", Mercury: "Ερμής", Venus: "Αφροδίτη", Mars: "Άρης", Jupiter: "Δίας", Saturn: "Κρόνος", Uranus: "Ουρανός", Neptune: "Ποσειδώνας" },
    tr: { Sun: "Güneş", Moon: "Ay", Mercury: "Merkür", Venus: "Venüs", Mars: "Mars", Jupiter: "Jüpiter", Saturn: "Satürn", Uranus: "Uranüs", Neptune: "Neptün" },
    ja: { Sun: "太陽", Moon: "月", Mercury: "水星", Venus: "金星", Mars: "火星", Jupiter: "木星", Saturn: "土星", Uranus: "天王星", Neptune: "海王星" },
    zh: { Sun: "太阳", Moon: "月亮", Mercury: "水星", Venus: "金星", Mars: "火星", Jupiter: "木星", Saturn: "土星", Uranus: "天王星", Neptune: "海王星" },
    ko: { Sun: "태양", Moon: "달", Mercury: "수성", Venus: "금성", Mars: "화성", Jupiter: "목성", Saturn: "토성", Uranus: "천왕성", Neptune: "해왕성" },
    ar: { Sun: "الشمس", Moon: "القمر", Mercury: "عطارد", Venus: "الزهرة", Mars: "المريخ", Jupiter: "المشتري", Saturn: "زحل", Uranus: "أورانوس", Neptune: "نبتون" }
}

var COUNTRY = {
    EE: "et", FI: "fi", SE: "sv", NO: "nb", DK: "da", IS: "is",
    DE: "de", AT: "de", LI: "de",
    NL: "nl", BE: "nl",
    FR: "fr", MC: "fr", LU: "fr",
    ES: "es", MX: "es", AR: "es", CL: "es", CO: "es", PE: "es", VE: "es", UY: "es", EC: "es", BO: "es", PY: "es", CU: "es",
    IT: "it", SM: "it", VA: "it",
    PT: "pt", BR: "pt",
    GB: "en", US: "en", IE: "en", AU: "en", NZ: "en", CA: "en", ZA: "en",
    PL: "pl", CZ: "cs", SK: "sk", HU: "hu",
    RU: "ru", UA: "uk", BY: "ru",
    LV: "lv", LT: "lt",
    GR: "el", CY: "el",
    TR: "tr",
    JP: "ja", CN: "zh", TW: "zh", HK: "zh", SG: "zh", KR: "ko",
    SA: "ar", AE: "ar", EG: "ar", QA: "ar", KW: "ar", JO: "ar", IQ: "ar", MA: "ar", DZ: "ar", TN: "ar",
    CH: "de"
}

var LANG_IDS = ["auto", "system", "en", "et", "fi", "sv", "nb", "da", "de", "nl", "fr", "es", "it", "pt", "pl", "cs", "sk", "hu", "ru", "uk", "lv", "lt", "el", "tr", "ja", "zh", "ko", "ar"]

function systemLanguage() {
    var n = ""
    try {
        n = Qt.locale().name || ""
    } catch (e) {
        n = ""
    }
    n = String(n).replace(/-/g, "_")
    var p = n.split("_")[0].toLowerCase()
    if (p === "no")
        p = "nb"
    // "C"/"POSIX" locales and anything unrecognised fall back to English
    // here rather than leaking a code no table has.
    return NAMES.hasOwnProperty(p) ? p : "en"
}

function languageFromCountry(alpha2) {
    if (!alpha2)
        return ""
    var k = String(alpha2).trim().toUpperCase()
    // hasOwnProperty: a junk code like "constructor" must not resolve
    // through the object prototype.
    return COUNTRY.hasOwnProperty(k) ? COUNTRY[k] : ""
}

function displayName(key, lang) {
    if (typeof key !== "string" || !key.length)
        return ""
    var l = String(lang || "en").toLowerCase().replace(/-/g, "_")
    l = l.split("_")[0]
    if (l === "no")
        l = "nb"
    var t = NAMES.hasOwnProperty(l) ? NAMES[l] : null
    if (t && typeof t[key] === "string" && t[key].length)
        return t[key]
    if (typeof NAMES.en[key] === "string")
        return NAMES.en[key]
    return key
}

function hasLanguage(lang) {
    var l = String(lang || "").toLowerCase().split(/[_-]/)[0]
    if (l === "no")
        l = "nb"
    return NAMES.hasOwnProperty(l)
}
