package dev.akash.skyplayer.tracks

import java.text.Normalizer
import java.util.Locale

/*
 * Sources write a language in every way there is: `en`, `eng`, `en-US`, `pt_BR`, `und`, nothing at
 * all, and extensions in words, `English`, `Português (Brasil)`. Here they all become one tag: the
 * shortest code, with the region or the script where one is told (`pt-BR`, `zh-Hant`).
 *
 * What takes what, the best first, as [distance] counts it:
 *
 * | wished  | 0 the same           | 1 the same kind   | 2 doesn't say which | 3 another kind     |
 * |---------|----------------------|-------------------|---------------------|--------------------|
 * | `pt`    | every Portuguese one |                   |                     |                    |
 * | `pt-BR` | `pt-BR`              |                   | `pt`                | `pt-PT`            |
 * | `es-MX` | `es-MX`              | `es-419`, `es-AR` | `es`                | `es-ES`            |
 * | `zh-TW` | `zh-TW`              | `zh-Hant`,`zh-HK` | `zh`                | `zh-Hans`, `zh-CN` |
 * | `nb`    | `nb`                 |                   | `no`                | `nn`               |
 *
 * Who names no region takes any. A track that names none goes before one that names another: `por`
 * may well be the Brazilian one that was wished for, `pt-PT` surely isn't. RFC 4647 looks tags up
 * in this order, and so does Media3 (`DefaultTrackSelector.java:3595`). Another region is still
 * better than another language. And a language that is only related is another one: Croatian isn't
 * Serbian, Indonesian isn't Malay.
 */

/** The tag of the language that [said] means, or null where it means none. */
internal fun languageTagOf(said: String?): String? {
    val text = said?.trim().orEmpty()
    return if (isLanguageCode(text)) tagOfCode(text) else Words(text).language()
}

/** Whether [said] is a code, `eng` or `pt_BR`, and not a word that a viewer could read. */
internal fun isLanguageCode(said: String) = CODE.matches(said.trim())

/**
 * The language of a track, from what the source declares and from the track's title. What is
 * declared goes first. The title may add the region to it: files say `por` and "Brazilian".
 */
internal fun languageOf(declared: String?, title: String?): String? {
    val tag = languageTagOf(declared)
    return when {
        title == null -> tag
        tag == null -> languageInTitle(title)
        Tag(tag).kind == null -> Words(title).kindOf(tag)
        else -> tag
    }
}

/** How far a track in the language [track] is from the [wished] one, both as tags; null: it is another one. */
internal fun distance(wished: String, track: String?): Int? {
    val wish = Tag(wished)
    val own = Tag(track ?: return null)
    return when {
        wish.family != own.family -> null
        wish.text == own.text -> 0
        // Except that "Chinese" alone doesn't mean Cantonese.
        wish.kind == null -> if (own.kind == CANTONESE) 3 else 0
        wish.kind == own.kind -> 1
        own.kind == null -> 2
        else -> 3
    }
}

/** What a viewer reads for a language, `Portuguese (Brazil)`: in English, as streams mostly do. */
internal fun languageName(tag: String): String {
    val locale = Locale.forLanguageTag(tag)
    val parts = tag.split('-')
    val language = NAMES[parts[0]] ?: locale.getDisplayLanguage(Locale.ENGLISH).ifEmpty { parts[0] }
    val kinds = parts.drop(1).map {
        when {
            it == "Hant" -> "Traditional"
            it == "Hans" -> "Simplified"
            it == LATIN_AMERICA -> "Latin America"
            it.length == SCRIPT -> locale.getDisplayScript(Locale.ENGLISH)
            else -> locale.getDisplayCountry(Locale.ENGLISH)
        }
    }
    return if (kinds.isEmpty()) language else kinds.joinToString(prefix = "$language (", postfix = ")")
}

private const val CANTONESE = "yue"
private const val LATIN_AMERICA = "419"
private const val SCRIPT = 4

/** A tag, by what tells it from the others of its language. */
private class Tag(val text: String) {
    private val language = text.substringBefore('-')
    private val script = text.split('-').drop(1).firstOrNull { it.length == SCRIPT }
    private val region = text.split('-').drop(1).firstOrNull { it.length != SCRIPT }

    /** The language that this one is a kind of; mostly itself. */
    val family = when (language) {
        "nb", "nn" -> "no"
        CANTONESE -> "zh"
        else -> language
    }

    /** Which kind it is. Chinese goes by the script, and Spanish only by the side of the ocean. */
    val kind = when {
        family != language -> language
        language == "zh" -> script ?: region?.let { if (it in setOf("TW", "HK", "MO")) "Hant" else "Hans" }
        language == "es" -> region?.let { if (it == "ES") it else LATIN_AMERICA }
        else -> script ?: region
    }
}

private val CODE = Regex("[A-Za-z]{2,3}(?:[-_][A-Za-z0-9]+)*")

/** Codes for "no language", "several" and "not known". */
private val NO_LANGUAGE = setOf("und", "mis", "mul", "zxx", "qaa")

private fun tagOfCode(code: String): String? {
    val parts = code.lowercase().split('-', '_')
    if (parts[0] in NO_LANGUAGE) return null
    KIND_CODES[parts[0]]?.let { return it }
    // Media3 puts some languages under the one they belong to (`Util.java:4464`), `hbs-hrv` for
    // what the source calls `hr`. The second code is then the one to go by.
    val inner = parts.getOrNull(1)?.takeIf { it.length == 3 }?.let { CODES[it] ?: KIND_CODES[it] }
    val language = inner ?: CODES[parts[0]] ?: SHORT_CODES[parts[0]] ?: parts[0]
    val rest = parts.drop(1)
    val script = rest.firstOrNull { it.length == SCRIPT && it.all(Char::isLetter) }
        ?.replaceFirstChar(Char::uppercaseChar)
    val region = rest.firstNotNullOfOrNull { regionOf(it, language) }
    return listOfNotNull(language, script, region).joinToString("-")
}

private fun regionOf(said: String, language: String): String? {
    val region = said.uppercase()
    return when {
        said.length == 3 && said.all { it in '0'..'9' } -> said
        // Which only Spanish has: Laos and nothing at all, if they were countries.
        language == "es" && region in setOf("LA", "XL") -> LATIN_AMERICA
        region == "UK" -> "GB"
        // `en-EN` is written too, and says nothing.
        region in COUNTRIES -> region
        else -> null
    }
}

private val COUNTRIES by lazy { Locale.getISOCountries().toSet() }

/** For languages that the table below doesn't have: `cy` for `cym`, as Media3 has it. */
private val SHORT_CODES by lazy {
    Locale.getISOLanguages().associateBy { runCatching { Locale.forLanguageTag(it).isO3Language }.getOrDefault(it) }
}

/** What a source wrote in words, for looking names up in. */
private class Words(private val text: String) {
    /** The words between single spaces, and one at either end. */
    private val asWritten = NO_WORD.replace(" ${normal(text)} ", " ")
    private val lower = asWritten.lowercase()

    /** In capitals where the name is: `US` is a country, "us" is not. */
    private operator fun contains(name: Name) = name.text in (if (name.hasCapitals) asWritten else lower)

    fun language(): String? {
        val named = PHRASES.firstOrNull { it.first in this }?.second
            ?: lower.splitToSequence(' ').firstNotNullOfOrNull { WORDS[it] }
            ?: return tag()
        return if (Tag(named).kind == null) kindOf(named) else named
    }

    /** [language], with its region or script where the words tell it. */
    fun kindOf(language: String): String =
        tag()?.takeIf { Tag(it).family == language }
            ?: KINDS.firstOrNull { kind ->
                Tag(kind.tag).family == language && kind.names.any { it in this && !isCodeInFront(it, language) }
            }?.tag
            ?: language

    /** `PT - Português` begins with the language and not with the country. */
    private fun isCodeInFront(name: Name, language: String) =
        asWritten.startsWith(name.text) && name.text.trim() == language.uppercase()

    /** A tag among the words, `Português [PT-BR]`, if it is a well-known one: `Hi-Fi` isn't. */
    private fun tag(): String? = TAG.findAll(text).firstNotNullOfOrNull { match ->
        tagOfCode(match.value)?.takeIf { tag ->
            val found = Tag(tag)
            found.kind != null && KINDS.any { Tag(it.tag).run { family == found.family && kind == found.kind } }
        }
    }
}

private val NO_WORD = Regex("[^\\p{L}\\p{M}\\p{N}]+")
private val TAG = Regex("(?<![\\p{L}\\p{N}])[A-Za-z]{2,3}[-_](?:[A-Za-z]{2}|[A-Za-z]{4}|419)(?![\\p{L}\\p{N}])")

/** Letters with marks can be written in two ways. */
internal fun normal(text: String) = Normalizer.normalize(text, Normalizer.Form.NFC)

/**
 * The language that a title names: `Hindi DD 5.1`, a name in the language's own script, or the
 * three letters that release groups put first, `Tam 5.1`, or into brackets. Those only count where
 * a label would go on after them, and not where they are a word: `Fra Diavolo` isn't French, `Ben
 * 2.0` isn't Bengali. From today's app (`track_language.dart`), which learned it from real files.
 */
private fun languageInTitle(title: String): String? {
    val text = title.trim()
    if (CODE.matches(text)) {
        val first = text.lowercase().substringBefore('-').substringBefore('_')
        val isWhole = first.length == text.length
        if (first in CODES || first in KIND_CODES) {
            tagOfCode(text)?.takeIf { if (isWhole) first !in EVERYDAY_WORDS else '-' in it }?.let { return it }
        }
        if (isWhole && first in EVERYDAY_WORDS) return null
    }
    Words(text).language()?.let { return it }
    val code = LEADING_CODE.find(text) ?: CODE_IN_BRACKETS.find(text) ?: return null
    return code.groupValues[1].lowercase().takeIf { it !in EVERYDAY_WORDS }?.let { CODES[it] }
}

private val LEADING_CODE = Regex(
    "^[^\\p{L}\\p{M}]*(\\p{L}{3})(?![\\p{L}\\p{M}])" +
        "(?:[\\s\\])\\}>]*$|\\s+-\\s|[\\s\\[\\]()\\{\\}<>|:,._/+-]*(?:\\d|(?:aac|he-?aac|e?-?ac-?3|ddp?|dts|truehd|" +
        "atmos|flac|alac|opus|vorbis|mp[23]|l?pcm|stereo|mono|surround|dolby|sdh|cc|forced|full|signs|dub(?:bed)?|" +
        "subs?|audio|org|original)(?![\\p{L}\\p{M}])))",
    RegexOption.IGNORE_CASE,
)
private val CODE_IN_BRACKETS = Regex("[\\[(\\{](\\p{L}{3})[\\])\\}]")

/** Codes that are words, or names, before they are anyone's code. */
private val EVERYDAY_WORDS = (
    "alb arm bel ben cat ces chi dan ell est fil fin ice lit mac mar may mon nor ori pan per por pus ron rum sin " +
        "vie"
    ).split(' ').toSet()

/**
 * A name to look for among [Words]. Han, kana, Hangul and Thai are written without spaces, so
 * there it may be a part of what stands there.
 */
private class Name(name: String) {
    val hasCapitals = name.any(Char::isUpperCase)
    val text = if (name[0] in '\u0E00'..'\u0E7F' || name[0] in '\u2E80'..'\uD7FF') name else " $name "
}

/** One kind of a language, and the names that tell it once the language is known. */
private class Kind(val tag: String, val names: List<Name>)

private fun table(text: String) = text.trim().lines().map { line -> line.split('|').map(String::trim) }

private fun list(text: String, by: Char) = text.split(by).map(String::trim).filter(String::isNotEmpty)

private val LANGUAGE_TABLE by lazy { table(normal(LANGUAGES)) }
private val KIND_TABLE by lazy { table(normal(LANGUAGE_KINDS)) }

/** Every code of a language, to the one it goes by here. */
private val CODES: Map<String, String> by lazy {
    LANGUAGE_TABLE.flatMap { row -> list(row[0], ' ').let { codes -> codes.map { it to codes[0] } } }.toMap()
}

/** The codes that tell the kind too, OpenSubtitles' `pob` and the like. */
private val KIND_CODES: Map<String, String> by lazy {
    KIND_TABLE.flatMap { row -> list(row[1], ' ').map { it to row[0] } }.toMap()
}

private val NAMES: Map<String, String> by lazy {
    LANGUAGE_TABLE.associate { row -> row[0].substringBefore(' ') to list(row[1], ',')[0] }
}

/** Everything that names a language by itself, to its tag. */
private val ALL_NAMES: List<Pair<String, String>> by lazy {
    LANGUAGE_TABLE.flatMap { row -> list(row[1], ',').map { it.lowercase() to row[0].substringBefore(' ') } } +
        KIND_TABLE.flatMap { row -> list(row[2], ',').map { it to row[0] } }
}
private val WORDS: Map<String, String> by lazy { ALL_NAMES.toMap() }

/** Those that can't be found by going through the words one by one. */
private val PHRASES: List<Pair<Name, String>> by lazy {
    ALL_NAMES.map { (name, tag) -> Triple(name, Name(name), tag) }
        .filter { (name, looked, _) -> ' ' in name || looked.text == name }
        .map { (_, looked, tag) -> looked to tag }
}

private val KINDS: List<Kind> by lazy {
    KIND_TABLE.map { row -> Kind(row[0], (list(row[2], ',') + list(row[3], ',')).map(::Name)) }
}

/**
 * The codes of a language, its own first, then ISO 639-2 in both forms and retired ones; its name;
 * and what else releases call it. A code that isn't here stays as it is.
 */
private const val LANGUAGES = """
af afr | Afrikaans
am amh | Amharic
ar ara arb | Arabic, العربية, عربي
as asm | Assamese, অসমীয়া
az aze | Azerbaijani
be bel | Belarusian, беларуская
bg bul | Bulgarian, български
bn ben | Bengali, bangla, বাংলা
bs bos | Bosnian, bosanski
ca cat | Catalan, català
cs cze ces | Czech, čeština, česky
da dan | Danish, dansk
de ger deu | German, deutsch
el gre ell | Greek, ελληνικά
en eng | English
es spa | Spanish, español, espanol
et est | Estonian, eesti
eu baq eus | Basque, euskara
fa per fas | Persian, farsi, فارسی
fi fin | Finnish, suomi
fil tgl tl | Filipino, tagalog
fr fre fra | French, français, francais, vf, vfi
gl glg | Galician, gallegan, galego
gu guj | Gujarati, ગુજરાતી
he heb iw | Hebrew, עברית
hi hin | Hindi, हिन्दी, हिंदी
hr hrv | Croatian, hrvatski
hu hun | Hungarian, magyar
hy arm hye | Armenian
id ind in | Indonesian, bahasa, bahasa indonesia
is ice isl | Icelandic
it ita | Italian, italiano
ja jpn | Japanese, 日本語
ka geo kat | Georgian
kk kaz | Kazakh
km khm | Khmer
kn kan | Kannada, ಕನ್ನಡ
ko kor | Korean, 한국어
ku kur | Kurdish
lo lao | Lao
lt lit | Lithuanian, lietuvių
lv lav | Latvian, latviešu
mk mac mkd | Macedonian, македонски
ml mal | Malayalam, മലയാളം
mn mon | Mongolian
mr mar | Marathi, मराठी
ms may msa zsm | Malay, melayu, bahasa melayu, bahasa malaysia
my bur mya | Burmese
ne nep | Nepali
nl dut nld | Dutch, nederlands
no nor | Norwegian, norsk
or ori ory | Odia, oriya, ଓଡ଼ିଆ
pa pan | Punjabi, panjabi, ਪੰਜਾਬੀ
pl pol | Polish, polski
ps pus | Pashto, pushto
pt por | Portuguese, português, portugues
ro rum ron | Romanian, română, romana
ru rus | Russian, русский
si sin | Sinhala, sinhalese
sk slo slk | Slovak, slovenčina
sl slv | Slovenian, slovenščina
sq alb sqi | Albanian, shqip
sr srp scc | Serbian, srpski, српски
sv swe | Swedish, svenska
sw swa | Swahili
ta tam | Tamil, தமிழ்
te tel | Telugu, తెలుగు
th tha | Thai, ไทย
tr tur | Turkish, türkçe, turkce
tw twi | Twi
uk ukr | Ukrainian, українська
ur urd | Urdu, اردو
uz uzb | Uzbek
vi vie | Vietnamese, tiếng việt
yi yid ji | Yiddish
zh chi zho cmn zhe ze | Chinese, 中文, mandarin, 普通话, 國語, 国语
"""

/**
 * The kinds of a language that viewers tell apart: the tag, the codes that mean it (OpenSubtitles'
 * and Microsoft's), the names that need no language beside them, and those that do.
 */
private const val LANGUAGE_KINDS = """
en-US | | | US, USA, american, united states
en-GB | | | UK, GB, british, united kingdom
en-AU | | | AU, australian, australia
es-419 | spl ea | latino, latinoamérica, latinoamerica | latin, latam, latin america, latin american, américa latina
es-ES | spn sp | castellano, castilian | ES, spain, españa, espana, european, peninsular, iberian
es-MX | | | MX, mexico, méxico, mexican, mexicano
fr-CA | | vfq, québécois, quebecois | CA, canada, canadian, canadien, québec, quebec
fr-FR | | vff, truefrench | FR, france, european
nb | nob | bokmål, bokmal, norwegian bokmål, norwegian bokmal |
nl-BE | | flemish, vlaams | BE, belgium, belgian
nn | nno | nynorsk, norwegian nynorsk |
pt-BR | pob pb | brazilian, brasileiro | BR, brazil, brasil
pt-PT | | | PT, portugal, european, europeu, iberian
sr-Cyrl | | ћирилица | cyrillic, ćirilica, cirilica
sr-Latn | | | latin, latinica
yue | yue | cantonese, 粤语, 粵語, 廣東話, 广东话 |
zh-Hans | zhs chs | 简体, 簡體, 简中, 簡中 | simplified, CN, CHS, mainland
zh-Hant | zht cht | 繁體, 繁体, 繁中, 正體 | traditional, TW, HK, CHT, taiwan, taiwanese, hong kong, 台灣, 香港
"""
