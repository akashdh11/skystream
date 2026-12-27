/// Lines of a subtitle file in many languages, as [film] writes them.
enum SubtitleFiles {
  /// A file of the length of a real one: the detection of an encoding goes by how often letters occur.
  static func film(_ language: String, times: Int = 20) -> String {
    let lines = (0..<times).flatMap { _ in sentences[language] ?? [] }
    return lines.enumerated().map { number, line in
      "\(number + 1)\r\n00:\(10 + number / 10):\(10 + 4 * (number % 10)),000 --> 00:\(10 + number / 10):"
        + "\(12 + 4 * (number % 10)),500\r\n\(line)\r\n\r\n"
    }.joined()
  }

  /// The same as an ASS file. Each event says what kind it is, its times, its style and its effects before its words.
  static func ass(_ film: String, effects: String = "") -> String {
    let events = film.components(separatedBy: "\r\n\r\n").compactMap { entry in
      let lines = entry.components(separatedBy: "\r\n")
      return lines.count < 3 ? nil : "Dialogue: 0,0:00:01.00,0:00:02.00,Default,,0,0,0,,\(effects)\(lines[2])\\N\r\n"
    }
    return """
      [Script Info]\r
      Title: The translation of a film\r
      ScriptType: v4.00+\r
      [V4+ Styles]\r
      Format: Name, Fontname, Fontsize, PrimaryColour, Bold, Italic, Alignment, MarginL, MarginR, Encoding\r
      Style: Default,Arial,20,&H00FFFFFF,-1,0,2,10,10,1\r
      [Events]\r
      Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text\r\n
      """ + events.joined()
  }

  static let sentences: [String: [String]] = [
    "ru": [
      "Где ты был вчера вечером?", "Я ждал тебя у вокзала до полуночи.", "Поезд опоздал, а телефон разрядился.",
      "Ладно, теперь это уже не важно.", "Садись в машину, нам пора ехать.", "Он знает, что мы взяли деньги.",
      "Тише! Кто-то идёт по лестнице.", "Это всего лишь соседская кошка.",
    ],
    "uk": [
      "Де ти був учора ввечері?", "Я чекав на тебе біля вокзалу до півночі.",
      "Потяг запізнився, а телефон розрядився.", "Гаразд, тепер це вже не має значення.",
      "Сідай у машину, нам час їхати.", "Він знає, що ми взяли гроші.", "Тихіше! Хтось іде сходами.",
      "Це лише сусідська кішка.",
    ],
    "bg": [
      "Къде беше снощи?", "Чаках те на гарата до полунощ.", "Влакът закъсня, а телефонът ми падна.",
      "Добре, вече няма значение.", "Качвай се в колата, трябва да тръгваме.", "Той знае, че взехме парите.",
      "Тихо! Някой се качва по стълбите.", "Това е само котката на съседите.",
    ],
    "el": [
      "Πού ήσουν χθες το βράδυ;", "Σε περίμενα στον σταθμό μέχρι τα μεσάνυχτα.",
      "Το τρένο άργησε και το τηλέφωνο έκλεισε.", "Εντάξει, τώρα δεν έχει πια σημασία.",
      "Μπες στο αυτοκίνητο, πρέπει να φύγουμε.", "Ξέρει ότι πήραμε τα λεφτά.", "Ησυχία! Κάποιος ανεβαίνει τη σκάλα.",
      "Είναι μόνο η γάτα του γείτονα.",
    ],
    "ar": [
      "أين كنت الليلة الماضية؟", "انتظرتك في المحطة حتى منتصف الليل.", "تأخر القطار وانتهت بطارية الهاتف.",
      "حسنا، لم يعد الأمر مهما الآن.", "اركب السيارة، علينا أن نذهب.", "إنه يعرف أننا أخذنا المال.",
      "اصمت! هناك شخص يصعد الدرج.", "إنها مجرد قطة الجيران.",
    ],
    "he": [
      "בוקר טוב, איך ישנת?", "חיכיתי לך בתחנה עד חצות.", "הרכבת איחרה והטלפון נכבה.", "טוב, עכשיו זה כבר לא משנה.",
      "תיכנס למכונית, אנחנו חייבים לנסוע.", "הוא יודע שלקחנו את הכסף.", "שקט! מישהו עולה במדרגות.",
      "זה רק החתול של השכנים.",
    ],
    "fr": [
      "Où étais-tu hier soir ?", "Je t'ai attendue à la gare jusqu'à minuit.",
      "Ma sœur était en retard et mon téléphone déchargé.", "Ça va, ce n'est plus très important.",
      "Monte dans la voiture, il faut y aller.", "Il sait que nous avons volé l'argent.",
      "Silence ! Quelqu'un monte l'escalier.", "Ce n'est que le chat des voisins, là-bas.",
    ],
    "de": [
      "Wo warst du gestern Abend?", "Ich habe bis Mitternacht am Bahnhof auf dich gewartet.",
      "Der Zug war verspätet und das Handy leer.", "Schon gut, das ist jetzt nicht mehr wichtig.",
      "Steig ins Auto, wir müssen los.", "Er weiß, dass wir das Geld genommen haben.",
      "Leise! Jemand kommt die Treppe hoch.", "Das ist bloß die Katze der Nachbarn. Schöne Grüße!",
    ],
    "es": [
      "¿Dónde estabas anoche?", "Te esperé en la estación hasta medianoche.",
      "El tren llegó tarde y el teléfono se apagó.", "Está bien, ahora ya no importa.",
      "Sube al coche, tenemos que irnos.", "Él sabe que cogimos el dinero.",
      "¡Silencio! Alguien sube por la escalera.", "Sólo es el gato de los vecinos, mañana volverá.",
    ],
    "pt": [
      "Onde é que você estava ontem à noite?", "Esperei por você na estação até à meia-noite.",
      "O trem atrasou e o telefone descarregou.", "Está bem, agora já não é importante.",
      "Entre no carro, não temos tempo.", "Ele sabe que nós pegamos o dinheiro.",
      "Silêncio! Alguém está subindo a escada.", "É só o gato dos vizinhos, coração.",
    ],
    "tr": [
      "Dün gece neredeydin?", "Seni gece yarısına kadar istasyonda bekledim.",
      "Tren geç kaldı, telefonun şarjı bitti.", "Tamam, artık önemli değil.", "Arabaya bin, gitmemiz gerekiyor.",
      "Parayı aldığımızı biliyor.", "Sessiz ol! Biri merdivenden çıkıyor.", "Sadece komşunun kedisi, ağlama şimdi.",
    ],
    "pl": [
      "Gdzie byłeś wczoraj wieczorem?", "Czekałem na ciebie na dworcu do północy.",
      "Pociąg się spóźnił, a telefon się rozładował.", "Dobrze, teraz to już nieważne.",
      "Wsiadaj do samochodu, musimy jechać.", "On wie, że wzięliśmy pieniądze.", "Cicho! Ktoś idzie po schodach.",
      "To tylko kot sąsiadów, śpij już.",
    ],
    "cs": [
      "Kde jsi byl včera večer?", "Čekal jsem na tebe na nádraží až do půlnoci.",
      "Vlak měl zpoždění a telefon se vybil.", "Dobře, teď už na tom nezáleží.", "Nasedni do auta, musíme jet.",
      "Ví, že jsme vzali ty peníze.", "Ticho! Někdo jde po schodech.", "To je jenom kočka od sousedů, žádný strach.",
    ],
    "hu": [
      "Hol voltál tegnap este?", "Éjfélig vártam rád az állomáson.", "Késett a vonat, és lemerült a telefon.",
      "Jól van, most már nem számít.", "Szállj be a kocsiba, mennünk kell.", "Tudja, hogy elvittük a pénzt.",
      "Csend! Valaki jön fel a lépcsőn.", "Csak a szomszédok macskája, ne félj tőle, ő hűséges.",
    ],
    "it": [
      "Dov'eri ieri sera?", "Ti ho aspettato alla stazione fino a mezzanotte.",
      "Il treno era in ritardo e il telefono era scarico.", "Va bene, ormai non è più importante.",
      "Sali in macchina, dobbiamo andare.", "Lui sa che abbiamo preso i soldi.", "Silenzio! C'è qualcuno sulle scale.",
      "È solo il gatto dei vicini, là fuori.",
    ],
    // These two have few letters of their own.
    "sl": [
      "Kje si bil sinoči?", "Dolgo sem te iskal na postaji.", "Vlak je zamujal, telefon pa se je izpraznil.",
      "V redu, zdaj to ni pomembno.", "Pojdi v avto, moramo iti.", "Ve, da smo vzeli denar.",
      "Tiho! Nekdo gre po stopnicah.", "To je samo sosedova mačka, spi naprej, že spi.",
    ],
    "hr": [
      "Gdje si bio sinoć?", "Dugo sam te tražio na kolodvoru.", "Vlak je kasnio, a telefon se ispraznio.",
      "Dobro, to sada nema veze.", "Sjedni u auto, moramo dalje.", "Zna da smo uzeli novac.",
      "Tiho! Netko se penje stubama.", "To je samo susjedova mačka, spavaj dalje.",
    ],
    "ro": [
      "Unde ai fost aseară?", "Te-am aşteptat la gară până la miezul nopţii.",
      "Trenul a întârziat, iar telefonul s-a descărcat.", "Bine, acum nu mai contează.",
      "Urcă în maşină, trebuie să plecăm.", "Ştie că am luat banii.", "Linişte! Cineva urcă scările.",
      "E doar pisica vecinilor.",
    ],
    "nl": [
      "Waar was je gisteravond?", "Ik heb tot middernacht op het station gewacht.",
      "De trein was te laat en mijn telefoon was leeg.", "Goed, het maakt nu niet meer uit.",
      "Stap in de auto, we moeten gaan.", "Hij weet dat we het geld hebben.", "Stil! Er komt iemand de trap op.",
      "Het is maar één kat van de buren, hè?",
    ],
    "da": [
      "Hvor var du i går aftes?", "Jeg ventede på dig på stationen til midnat.",
      "Toget var forsinket, og telefonen løb tør.", "Godt, det er ikke vigtigt længere.",
      "Sæt dig ind i bilen, vi skal af sted.", "Han ved, at vi tog pengene.",
      "Stille! Der kommer nogen op ad trappen.", "Det er bare naboens kat.",
    ],
    "lt": [
      "Kur tu buvai vakar vakare?", "Laukiau tavęs stotyje iki vidurnakčio.",
      "Traukinys vėlavo, o telefonas išsikrovė.", "Gerai, dabar tai jau nesvarbu.",
      "Sėsk į mašiną, mums laikas važiuoti.", "Jis žino, kad mes paėmėme pinigus.", "Tyliau! Kažkas lipa laiptais.",
      "Tai tik kaimynų katė.",
    ],
    "zh": [
      "你昨天晚上去哪儿了？", "我在车站等你等到半夜。", "火车晚点了，手机也没电了。", "好吧，现在已经不重要了。", "上车，我们该走了。", "他知道我们拿了钱。", "安静！有人上楼了。",
      "那只是邻居家的猫。",
    ],
    "zh-Hant": [
      "你昨天晚上去哪兒了？", "我在車站等你等到半夜。", "火車誤點了，手機也沒電了。", "好吧，現在已經不重要了。", "上車，我們該走了。", "他知道我們拿了錢。", "安靜！有人上樓了。",
      "那只是鄰居家的貓。",
    ],
    "ja": [
      "昨日の夜はどこにいたの？", "駅で真夜中まで待っていたんだ。", "電車が遅れて、携帯の電池も切れた。", "もういいよ、今さら関係ない。", "車に乗って、もう行かないと。",
      "あいつは俺たちが金を取ったことを知っている。", "静かに！誰かが階段を上がってくる。", "ただの隣の猫だよ。",
    ],
    "ko": [
      "어젯밤에 어디 있었어?", "역에서 자정까지 널 기다렸어.", "기차가 늦었고 전화기는 꺼졌어.", "괜찮아, 이제 중요하지 않아.", "차에 타, 우리 가야 해.",
      "그는 우리가 돈을 가져간 걸 알아.", "조용히! 누가 계단을 올라오고 있어.", "그냥 이웃집 고양이야.",
    ],
    "th": [
      "เมื่อคืนคุณอยู่ที่ไหน", "ฉันรอคุณที่สถานีจนถึงเที่ยงคืน", "รถไฟมาช้าและโทรศัพท์แบตหมด",
      "ไม่เป็นไร… ตอนนี้ไม่สำคัญแล้ว", "ขึ้นรถเถอะ เราต้องไปแล้ว", "เขารู้ว่าเราเอาเงินไป", "เงียบ… มีคนกำลังขึ้นบันได",
      "แค่แมวของเพื่อนบ้าน",
    ],
  ]
}
