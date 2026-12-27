/// A language under one code, whichever way the source writes it, and what its
/// tag says beyond that: `pt` and `-br` for `pt-BR` and for `por_BR`.
typedef LanguageTag = ({String language, String region});

/// Reads [tag]: an ISO 639 code of two or three letters, with or without a
/// region, or a language's name. Null when it names no language.
LanguageTag? parseLanguageTag(String? tag) {
  final text = (tag ?? '').trim().toLowerCase();
  final parts = _tag.firstMatch(text);
  if (parts == null) {
    final language = languageNamedIn(text);
    return language == null ? null : (language: language, region: '');
  }
  final code = parts[1]!;
  if (_noLanguage.contains(code)) return null;
  // A code that isn't in the table stands for itself.
  final language = _byCode[code] ?? code;
  final region = parts[2]!.replaceAll('_', '-');
  return (
    language: language,
    region: region.isEmpty ? _regionOf[code] ?? '' : region,
  );
}

/// The language that [label] has the name of, as in "Hindi DD 5.1", or null.
/// Codes don't count: too many are words, or the "Fin" of a film.
String? languageNamedIn(String label) {
  for (final word in _words.allMatches(label.toLowerCase())) {
    final language = _byName[word[0]];
    if (language != null) return language;
  }
  return null;
}

final _tag = RegExp(r'^([a-z]{2,3})((?:[-_][a-z0-9]+)*)$');
final _words = RegExp(r'[\p{L}\p{M}]+', unicode: true);

/// Unknown, no language at all, several, and one without a code.
const _noLanguage = {'und', 'zxx', 'mul', 'mis'};

/// The codes that OpenSubtitles has for a language of one region.
const _regionOf = {
  ...{'pob': '-br', 'pb': '-br'},
  ...{'spl': '-419', 'ea': '-419'},
  ...{'zht': '-hant', 'zt': '-hant'},
};

final _byCode = _readTable(0);
final _byName = _readTable(1);

Map<String, String> _readTable(int column) => {
  for (final line in _languages.trim().split('\n'))
    for (final word in line.split(':')[column].trim().split(' '))
      word: line.substring(0, line.indexOf(' ')),
};

/// The languages media come in. First the codes: the one of ISO 639-1, those of
/// 639-2, retired ones and those only OpenSubtitles has. Then the names.
const _languages = '''
af afr: afrikaans
am amh: amharic
ar ara: arabic العربية
as asm: assamese অসমীয়া অসমী\u09DFা
az aze: azerbaijani
be bel: belarusian беларуская
bg bul: bulgarian български
bn ben: bengali bangla বাংলা
bs bos: bosnian
ca cat: catalan català
cs cze ces: czech čeština
da dan: danish dansk
de ger deu: german deutsch
el gre ell: greek ελληνικά
en eng: english
es spa spl spn ea sp: spanish español espanol castellano
et est: estonian
eu baq eus: basque
fa per fas: persian farsi فارسی
fi fin: finnish suomi
fil tgl tl: filipino tagalog
fr fre fra: french français francais
gl glg: galician
gu guj: gujarati ગુજરાતી
he heb iw: hebrew עברית
hi hin: hindi हिन्दी हिंदी
hr hrv: croatian hrvatski
hu hun: hungarian magyar
hy arm hye: armenian
id ind in: indonesian indonesia
is ice isl: icelandic
it ita: italian italiano
ja jpn: japanese 日本語
ka geo kat: georgian
kk kaz: kazakh
km khm: khmer
kn kan: kannada ಕನ್ನಡ
ko kor: korean 한국어
ku kur: kurdish
lo lao: lao
lt lit: lithuanian
lv lav: latvian latviešu
mk mac mkd: macedonian македонски
ml mal: malayalam മലയാളം
mn mon: mongolian
mr mar: marathi मराठी
ms may msa: malay melayu
my bur mya: burmese
ne nep: nepali नेपाली
nl dut nld: dutch nederlands flemish
no nor nb nob nn nno: norwegian norsk
or ori ory: odia oriya ଓଡ଼ିଆ \u0B13\u0B5C\u0B3F\u0B06
pa pan: punjabi panjabi ਪੰਜਾਬੀ
pl pol: polish polski
ps pus: pashto pushto
pt por pob pb: portuguese português portugues
ro rum ron: romanian română romana
ru rus: russian русский
si sin: sinhala sinhalese සිංහල
sk slo slk: slovak
sl slv: slovenian
sq alb sqi: albanian
sr srp scc: serbian srpski
sv swe: swedish svenska
sw swa: swahili
ta tam: tamil தமிழ்
te tel: telugu తెలుగు
th tha: thai ไทย
tr tur: turkish türkçe turkce
uk ukr: ukrainian українська
ur urd: urdu اردو
uz uzb: uzbek
vi vie: vietnamese việt
zh chi zho cmn yue zht zt zhe ze: chinese mandarin cantonese 中文
''';
