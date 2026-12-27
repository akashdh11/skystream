/// The three letters of ISO 639-2 that a file names a language by, for the way a
/// list writes it: `en`, `en-US`, `ger`. Null when it names none. A code that
/// isn't known here stands for itself.
String? languageForFile(String? tag) {
  final code = _tag.firstMatch(tag?.trim().toLowerCase() ?? '')?.group(1);
  if (code == null || _none.contains(code)) return null;
  if (code.length == 3) return _other[code] ?? code;
  return _ofTwo[code];
}

/// The same for a track whose list may write out what it is: `English`,
/// `Hindi 5.1`, `[Tamil] AAC`. The [language] counts, and the [name] when that
/// says nothing.
String? languageOfTrack(String? language, String name) =>
    languageForFile(language) ??
    _languageIn(language ?? '') ??
    languageForFile(name) ??
    _languageIn(name);

/// The first language that [text] has a word for.
String? _languageIn(String text) => text
    .toLowerCase()
    .split(_between)
    .map((word) => _byName[word])
    .nonNulls
    .firstOrNull;

/// What lies between two words. The signs of Indian scripts are parts of theirs.
final RegExp _between = RegExp(r'[^\p{L}\p{M}]+', unicode: true);

/// The languages that films are dubbed in, in English and as they call
/// themselves.
const Map<String, String> _byName = {
  ...{'english': 'eng', 'hindi': 'hin', 'हिन्दी': 'hin', 'हिंदी': 'hin'},
  ...{'tamil': 'tam', 'தமிழ்': 'tam', 'telugu': 'tel', 'తెలుగు': 'tel'},
  ...{'malayalam': 'mal', 'മലയാളം': 'mal', 'kannada': 'kan', 'ಕನ್ನಡ': 'kan'},
  ...{'bengali': 'ben', 'bangla': 'ben', 'বাংলা': 'ben', 'marathi': 'mar'},
  ...{'मराठी': 'mar', 'gujarati': 'guj', 'ગુજરાતી': 'guj', 'punjabi': 'pan'},
  ...{'ਪੰਜਾਬੀ': 'pan', 'urdu': 'urd', 'اردو': 'urd', 'odia': 'ori'},
  ...{'oriya': 'ori', 'ଓଡ଼ିଆ': 'ori', 'assamese': 'asm', 'অসমীয়া': 'asm'},
  ...{'bhojpuri': 'bho', 'भोजपुरी': 'bho', 'nepali': 'nep', 'नेपाली': 'nep'},
  ...{'sinhala': 'sin', 'spanish': 'spa', 'español': 'spa', 'latino': 'spa'},
  ...{'castellano': 'spa', 'french': 'fra', 'français': 'fra'},
  ...{'german': 'deu', 'deutsch': 'deu', 'italian': 'ita', 'italiano': 'ita'},
  ...{'portuguese': 'por', 'português': 'por', 'dutch': 'nld'},
  ...{'nederlands': 'nld', 'russian': 'rus', 'русский': 'rus'},
  ...{'ukrainian': 'ukr', 'українська': 'ukr', 'polish': 'pol'},
  ...{'polski': 'pol', 'czech': 'ces', 'čeština': 'ces', 'hungarian': 'hun'},
  ...{'magyar': 'hun', 'romanian': 'ron', 'română': 'ron', 'greek': 'ell'},
  ...{'ελληνικά': 'ell', 'turkish': 'tur', 'türkçe': 'tur', 'arabic': 'ara'},
  ...{'العربية': 'ara', 'hebrew': 'heb', 'עברית': 'heb', 'persian': 'fas'},
  ...{'farsi': 'fas', 'فارسی': 'fas', 'japanese': 'jpn', '日本語': 'jpn'},
  ...{'korean': 'kor', '한국어': 'kor', 'chinese': 'zho', 'mandarin': 'zho'},
  ...{'中文': 'zho', 'thai': 'tha', 'ไทย': 'tha', 'vietnamese': 'vie'},
  ...{'việt': 'vie', 'indonesian': 'ind', 'indonesia': 'ind', 'malay': 'msa'},
  ...{'melayu': 'msa', 'filipino': 'fil', 'tagalog': 'tgl', 'swedish': 'swe'},
  ...{'svenska': 'swe', 'norwegian': 'nor', 'norsk': 'nor', 'danish': 'dan'},
  ...{'dansk': 'dan', 'finnish': 'fin', 'suomi': 'fin'},
};

final RegExp _tag = RegExp(r'^([a-z]{2,3})(?:[-_][a-z0-9]+)*$');

/// Unknown, no language at all, several, one without a code.
const Set<String> _none = {'und', 'zxx', 'mul', 'mis'};

/// The second code that some languages have, from their English name.
const Map<String, String> _other = {
  ...{'alb': 'sqi', 'arm': 'hye', 'baq': 'eus', 'bur': 'mya', 'chi': 'zho'},
  ...{'cze': 'ces', 'dut': 'nld', 'fre': 'fra', 'geo': 'kat', 'ger': 'deu'},
  ...{'gre': 'ell', 'ice': 'isl', 'mac': 'mkd', 'mao': 'mri', 'may': 'msa'},
  ...{'per': 'fas', 'rum': 'ron', 'slo': 'slk', 'tib': 'bod', 'wel': 'cym'},
};

final Map<String, String> _ofTwo = {
  for (final pair in _pairs.trim().split(RegExp(r'\s+')))
    pair.substring(0, 2): pair.substring(3),
};

/// ISO 639-1 with ISO 639-2, and three retired codes that lists still have.
const String _pairs = '''
aa-aar ab-abk ae-ave af-afr ak-aka am-amh an-arg ar-ara as-asm av-ava ay-aym
az-aze ba-bak be-bel bg-bul bi-bis bm-bam bn-ben bo-bod br-bre bs-bos ca-cat
ce-che ch-cha co-cos cr-cre cs-ces cu-chu cv-chv cy-cym da-dan de-deu dv-div
dz-dzo ee-ewe el-ell en-eng eo-epo es-spa et-est eu-eus fa-fas ff-ful fi-fin
fj-fij fo-fao fr-fra fy-fry ga-gle gd-gla gl-glg gn-grn gu-guj gv-glv ha-hau
he-heb hi-hin ho-hmo hr-hrv ht-hat hu-hun hy-hye hz-her ia-ina id-ind ie-ile
ig-ibo ii-iii ik-ipk io-ido is-isl it-ita iu-iku ja-jpn jv-jav ka-kat kg-kon
ki-kik kj-kua kk-kaz kl-kal km-khm kn-kan ko-kor kr-kau ks-kas ku-kur kv-kom
kw-cor ky-kir la-lat lb-ltz lg-lug li-lim ln-lin lo-lao lt-lit lu-lub lv-lav
mg-mlg mh-mah mi-mri mk-mkd ml-mal mn-mon mr-mar ms-msa mt-mlt my-mya na-nau
nb-nob nd-nde ne-nep ng-ndo nl-nld nn-nno no-nor nr-nbl nv-nav ny-nya oc-oci
oj-oji om-orm or-ori os-oss pa-pan pi-pli pl-pol ps-pus pt-por qu-que rm-roh
rn-run ro-ron ru-rus rw-kin sa-san sc-srd sd-snd se-sme sg-sag si-sin sk-slk
sl-slv sm-smo sn-sna so-som sq-sqi sr-srp ss-ssw st-sot su-sun sv-swe sw-swa
ta-tam te-tel tg-tgk th-tha ti-tir tk-tuk tl-tgl tn-tsn to-ton tr-tur ts-tso
tt-tat tw-twi ty-tah ug-uig uk-ukr ur-urd uz-uzb ve-ven vi-vie vo-vol wa-wln
wo-wol xh-xho yi-yid yo-yor za-zha zh-zho zu-zul iw-heb in-ind ji-yid
''';
