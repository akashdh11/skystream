# What 3.0 changed in the translations of 2.9.0

221 texts in 39 languages. Each was plainly wrong: a misspelled word, a word or letter of another language, two different buttons with the same words, a command where a state or a heading stands, a wrong placeholder, a word that means something else in a player, or words too long for their place on a phone. Two readers had to find it, the second without having seen the first one's reason; one came later, `accounts` in Bulgarian, when 3.0 got a page for profiles, and there the second reader knew the reason. All other texts of 2.9.0 stand as people wrote them.

Besides these, the texts that ended in three single dots, as `loading` and `searchHint`, end in the one sign "…" in every language: Android's screen reader read the dots as "3 Period". The entries below show the texts as they were before that.

`factoryReset` and `factoryResetDialogTitle` are new in every language, because the English is: it says "Full reset" now. It is the app that is reset, not the device, so no language names a factory there any more.

Each entry has the text's name in the language's file in `lib/l10n/`, and the English. If we were wrong, change it back: you know your language better.

## العربية (`app_ar.arb`): 6

- `searchHint`, "Search movies, series…"
  - was: ابحث عن أفلام وسلاسل...
  - now: ابحث عن أفلام ومسلسلات...
  - why: سلاسل are chains; series are مسلسلات everywhere else
- `playEpisodeOnly`, "{label} E{episode}"
  - was: {label} E{episode}
  - now: {label} ح{episode}
  - why: The Latin E was left, beside م and ح in `playEpisode`
- `enterVideoUrlHint`, "Enter video URL (http, magnet, etc.)"
  - was: أدخل رابط الفيديو (http, magnet, etc.)
  - now: أدخل رابط الفيديو (http أو magnet أو غيرهما)
  - why: "etc." was left in English
- `zoom`, "Zoom"
  - was: تغيير الحجم والتركيز
  - now: تكبير
  - why: Said "resizing and focus"
- `showDetails`, "Show details"
  - was: عرض التفاصيل
  - now: تفاصيل المسلسل
  - why: A heading, written as the command "show the details"
- `playing`, "Playing"
  - was: تشغيل
  - now: قيد التشغيل
  - why: A state, written as the command "Play"

## العربية (الشامية) (`app_ar_apc.arb`): 4

- `playEpisodeOnly`, "{label} E{episode}"
  - was: {label} E{episode}
  - now: {label} ح{episode}
  - why: The Latin E was left
- `showDetails`, "Show details"
  - was: عرض التفاصيل
  - now: تفاصيل المسلسل
  - why: A heading, written as "show the details"
- `playerForwardSeconds`, "{count, plural, =1{Forward {count} second} other{Forward {count} seconds}}"
  - was: {count, plural, =1{قدّم ثانية} other{قدّم {count} ثواني}}
  - now: {count, plural, =1{تقديم ثانية} =2{تقديم ثانيتين} few{تقديم {count} ثواني} many{تقديم {count} ثانية} other{تقديم {count} ثانية}}
  - why: A screen reader says it after the player has jumped, and "قدّم" and "رجّع" is a command to the listener
- `playerRewindSeconds`, "{count, plural, =1{Rewind {count} second} other{Rewind {count} seconds}}"
  - was: {count, plural, =1{رجّع ثانية} other{رجّع {count} ثواني}}
  - now: {count, plural, =1{ترجيع ثانية} =2{ترجيع ثانيتين} few{ترجيع {count} ثواني} many{ترجيع {count} ثانية} other{ترجيع {count} ثانية}}
  - why: A screen reader says it after the player has jumped, and "قدّم" and "رجّع" is a command to the listener

## অসমীয়া (`app_as.arb`): 13

- `dark`, "Dark"
  - was: ডার্ক
  - now: ডাৰ্ক
  - why: Written with the Bengali letter র, which Assamese doesn't have; its own is ৰ
- `bookmarks`, "Bookmarks"
  - was: বুকমার্ক
  - now: বুকমাৰ্ক
  - why: Written with the Bengali letter র; 2.9.0's other texts have বুকমাৰ্ক
- `explore`, "Explore"
  - was: অণ্বেষণ
  - now: অন্বেষণ
  - why: Misspelled with ণ্ব; Explore Anime and Explore Movies have অন্বেষণ
- `defaultHomeScreen`, "Default home screen"
  - was: ডিফৰ্ট হোম স্ক্ৰীণ
  - now: ডিফল্ট হোম স্ক্ৰীণ
  - why: ডিফৰ্ট is no word; every other "default" is ডিফল্ট
- `goToDownloads`, "Go to Downloads"
  - was: ডাউনলোণ্ডলৈ যাওক
  - now: ডাউনলোডলৈ যাওক
  - why: ডাউনলোণ্ড is a slip for ডাউনলোড
- `startupError`, "Startup error"
  - was: ষ্টাৰ্টআপ গৰাহ
  - now: ষ্টাৰ্টআপ ত্ৰুটি
  - why: গৰাহ is a mouthful of food; "error" is ত্ৰুটি everywhere else
- `doubleTapToSeek`, "Double tap to seek"
  - was: খুঁজিবলৈ দুবাৰ টেপ কৰক
  - now: আগ-পিছ কৰিবলৈ দুবাৰ টেপ কৰক
  - why: খুঁজিবলৈ is "to search" or "to ask for", not a jump in the film
- `swipeToSeek`, "Swipe to seek"
  - was: খুঁজিবলৈ সোয়াইপ কৰক
  - now: আগ-পিছ কৰিবলৈ ছোৱাইপ কৰক
  - why: খুঁজিবলৈ is "to search" or "to ask for", not a jump in the film; সোয়াইপ is the Bengali spelling
- `resume`, "Resume"
  - was: পুনৰ আৰম্ভ কৰক
  - now: অব্যাহত ৰাখক
  - why: পুনৰ আৰম্ভ কৰক are also the words of the button beside it, Start Over: a person who wants to go on loses their place
- `dismiss`, "Dismiss"
  - was: বাতিল কৰক
  - now: বন্ধ কৰক
  - why: বাতিল কৰক are the words of the button Cancel; nothing is cancelled here, a message goes away
- `showDetails`, "Show details"
  - was: বিৱৰণ দেখুৱাওক
  - now: টিভি শ্ব'ৰ বিৱৰণ
  - why: A heading, written as the command "show the details"; its pair Movie Details is চলচ্চিত্ৰৰ বিৱৰণ
- `playerForwardSeconds`, "{count, plural, =1{Forward {count} second} other{Forward {count} seconds}}"
  - was: {count, plural, =1{1 ছেকেণ্ড আগলৈ যাওক} other{{count} ছেকেণ্ড আগলৈ যাওক}}
  - now: {count, plural, =1{{count} ছেকেণ্ড আগলৈ} other{{count} ছেকেণ্ড আগলৈ}}
  - why: A screen reader says it after the player has jumped, and "যাওক" is a command to the listener
- `playerRewindSeconds`, "{count, plural, =1{Rewind {count} second} other{Rewind {count} seconds}}"
  - was: {count, plural, =1{1 ছেকেণ্ড পিছলৈ যাওক} other{{count} ছেকেণ্ড পিছলৈ যাওক}}
  - now: {count, plural, =1{{count} ছেকেণ্ড পিছলৈ} other{{count} ছেকেণ্ড পিছলৈ}}
  - why: A screen reader says it after the player has jumped, and "যাওক" is a command to the listener

## Azərbaycan dili (`app_az.arb`): 3

- `streamTorrent`, "Stream torrent"
  - was: Torrenti yayımla
  - now: Torrenti oynat
  - why: "yayımla" is to broadcast or publish: the button reads as sharing a torrent, not as playing it
- `playerForwardSeconds`, "{count, plural, =1{Forward {count} second} other{Forward {count} seconds}}"
  - was: {count, plural, =1{1 saniyə irəli sar} other{{count} saniyə irəli sar}}
  - now: {count, plural, =1{1 saniyə irəli} other{{count} saniyə irəli}}
  - why: A screen reader says it after the player has jumped, and "sar" is a command to the listener
- `playerRewindSeconds`, "{count, plural, =1{Rewind {count} second} other{Rewind {count} seconds}}"
  - was: {count, plural, =1{1 saniyə geri sar} other{{count} saniyə geri sar}}
  - now: {count, plural, =1{1 saniyə geri} other{{count} saniyə geri}}
  - why: A screen reader says it after the player has jumped, and "sar" is a command to the listener

## Беларуская (`app_be.arb`): 7

- `doubleTapToSeek`, "Double tap to seek"
  - was: Двайная заклаца для перамоткі
  - now: Двайны націск для перамоткі
  - why: "заклаца" is no Belarusian word; the app says "націсніце" for a tap
- `dohProvider`, "DoH provider"
  - was: Провайдэр DoH
  - now: Правайдэр DoH
  - why: "Провайдэр" is the Russian spelling; an о without the stress is а, and the app writes "правайдэр" everywhere else
- `noResultsFound`, "No results found."
  - was: Вынікаў не знойдзено.
  - now: Вынікаў не знойдзена.
  - why: "знойдзено" is a Russian ending; the word is "знойдзена"
- `playEpisodeOnly`, "{label} E{episode}"
  - was: {label} E{episode}
  - now: {label} Э{episode}
  - why: The Latin E was left, beside the Cyrillic С and Э in `playEpisode`
- `streamTorrent`, "Stream torrent"
  - was: Сторыміць торэнт
  - now: Стрыміць торэнт
  - why: "Сторыміць" is no word, a slip for "Стрыміць"
- `fit`, "Fit"
  - was: Запоўніць
  - now: Упісаць
  - why: "Запоўніць" is to fill the screen, which cuts the picture off; Fit shows the whole picture inside the screen
- `showDetails`, "Show details"
  - was: Паказаць дэталі
  - now: Дэталі серыяла
  - why: A heading over a series' details, written as the command "show the details"; the film's says "Дэталі фільма"

## Български (`app_bg.arb`): 7

- `doubleTapToSeek`, "Double tap to seek"
  - was: Двойно потупване за търсене
  - now: Двойно потупване за превъртане
  - why: "търсене" is a search; in the player this goes to another place in the film
- `swipeToSeek`, "Swipe to seek"
  - was: Плъзгане за търсене
  - now: Плъзгане за превъртане
  - why: "търсене" is a search; in the player this goes to another place in the film
- `seekDuration`, "Seek duration"
  - was: Продължителност на търсене
  - now: Стъпка на превъртане
  - why: "Продължителност на търсене" says how long a search takes; it is how far one jump goes
- `playEpisodeOnly`, "{label} E{episode}"
  - was: {label} E{episode}
  - now: {label} Е{episode}
  - why: The Latin E was left, beside the Cyrillic С and Е in `playEpisode`
- `showDetails`, "Show details"
  - was: Виж още
  - now: Детайли за сериала
  - why: A heading over a series' details, written as the command "see more"; the film's says "Детайли"
- `resetDataSubtitle`, "Clear settings, bookmarks, and history, keep extensions"
  - was: Изчисти натройки и БД, запази плъгини
  - now: Изчисти настройки и БД, запази плъгини
  - why: "натройки" for "настройки"
- `accounts`, "Accounts"
  - was: Профили
  - now: Акаунти
  - why: The new page for persons, Profiles, is "Профили" too, and both stand in one list of Settings

## বাংলা (`app_bn.arb`): 7

- `doubleTapToSeek`, "Double tap to seek"
  - was: খুঁজতে ডবল ট্যাপ করুন
  - now: এগোতে বা পেছাতে ডবল ট্যাপ করুন
  - why: খুঁজতে is "to search", not a jump in the film
- `swipeToSeek`, "Swipe to seek"
  - was: খুঁজতে সোয়াইপ করুন
  - now: এগোতে বা পেছাতে সোয়াইপ করুন
  - why: খুঁজতে is "to search", not a jump in the film
- `showDetails`, "Show details"
  - was: বিস্তারিত দেখুন
  - now: শো বিস্তারিত
  - why: A heading, written as the command "see the details", the same words as the button View Details; its pair Movie Details is সিনেমা বিস্তারিত
- `videoAlreadyDownloadedPrompt`, "This video is already downloaded. What would you like to do?"
  - was: এই ভিডিওটি ইতিমধ্যে ডাউনলোড করা হয়েছে। আপনি কি করতে চান?
  - now: এই ভিডিওটি ইতিমধ্যে ডাউনলোড করা হয়েছে। আপনি কী করতে চান?
  - why: কি makes it "do you want to do it?"; "what" is written কী
- `pending`, "Pending"
  - was: অপেক্ষমান
  - now: অপেক্ষমাণ
  - why: Misspelled with ন
- `playerForwardSeconds`, "{count, plural, =1{Forward {count} second} other{Forward {count} seconds}}"
  - was: {count, plural, =1{1 সেকেন্ড এগিয়ে যান} other{{count} সেকেন্ড এগিয়ে যান}}
  - now: {count, plural, =1{{count} সেকেন্ড এগিয়ে} other{{count} সেকেন্ড এগিয়ে}}
  - why: A screen reader says it after the player has jumped, and "যান" is a command to the listener
- `playerRewindSeconds`, "{count, plural, =1{Rewind {count} second} other{Rewind {count} seconds}}"
  - was: {count, plural, =1{1 সেকেন্ড পিছিয়ে যান} other{{count} সেকেন্ড পিছিয়ে যান}}
  - now: {count, plural, =1{{count} সেকেন্ড পিছিয়ে} other{{count} সেকেন্ড পিছিয়ে}}
  - why: A screen reader says it after the player has jumped, and "যান" is a command to the listener

## Čeština (`app_cs.arb`): 2

- `showDetails`, "Show details"
  - was: Zobrazit detaily
  - now: Podrobnosti o seriálu
  - why: A heading over a series' details, written as the command "Zobrazit detaily" (show the details), beside the button viewDetails "Zobrazit podrobnosti"; the one for a film is "Podrobnosti"
- `goLive`, "Go live"
  - was: Živě
  - now: Přejít na živé vysílání
  - why: A button that jumps to the live edge, written as the state "Živě", the same word as the badge LIVE ("ŽIVĚ"); `playerGoLive` says it as an action

## Deutsch (`app_de.arb`): 4

- `doubleTapToSeek`, "Double tap to seek"
  - was: Doppeltippen zum Suchen
  - now: Doppeltippen zum Spulen
  - why: "Suchen" is to search; a jump in the film is "spulen" everywhere else in the app
- `swipeToSeek`, "Swipe to seek"
  - was: Wischen zum Suchen
  - now: Wischen zum Spulen
  - why: "Suchen" is to search; a jump in the film is "spulen" everywhere else in the app
- `showDetails`, "Show details"
  - was: Details anzeigen
  - now: Serien-Details
  - why: A heading over the details of a series, beside "Film-Details"; it read as a command
- `trying`, "Trying"
  - was: Versuchen
  - now: Wird versucht
  - why: The state of a source; the infinitive reads as a button

## Ελληνικά (`app_el.arb`): 5

- `doubleTapToSeek`, "Double tap to seek"
  - was: Διπλό πάτημα για αναζήτηση
  - now: Διπλό πάτημα για άλμα μπρος ή πίσω
  - why: "αναζήτηση" is a search for titles; here it is a jump within the film
- `swipeToSeek`, "Swipe to seek"
  - was: Σύρετε για αναζήτηση
  - now: Σύρετε για άλμα μπρος ή πίσω
  - why: The same: "αναζήτηση" is a search, not a jump within the film
- `seekDuration`, "Seek duration"
  - was: Διάρκεια αναζήτησης
  - now: Διάρκεια άλματος
  - why: Reads as how long a search takes; it is how far one jump goes
- `showDetails`, "Show details"
  - was: Προβολή λεπτομερειών
  - now: Λεπτομέρειες σειράς
  - why: A heading over a series' details, written as the command "view details", the same words as the button viewDetails
- `goLive`, "Go live"
  - was: Ζωντανά
  - now: Μετάβαση στο ζωντανό
  - why: A button that jumps to the live point, written as "live", which reads as a state or a heading

## Español (`app_es.arb`): 4

- `doubleTapToSeek`, "Double tap to seek"
  - was: Doble toque para buscar
  - now: Doble toque para avanzar o retroceder
  - why: "buscar" is to search; seek is a jump in the film
- `swipeToSeek`, "Swipe to seek"
  - was: Deslizar para buscar
  - now: Deslizar para avanzar o retroceder
  - why: "buscar" is to search; seek is a jump in the film
- `seekDuration`, "Seek duration"
  - was: Duración de búsqueda
  - now: Duración del salto
  - why: Read as how long a search takes
- `showDetails`, "Show details"
  - was: Ver detalles
  - now: Detalles de la serie
  - why: A heading over a series' details, written as the command "view details"

## Français (`app_fr.arb`): 2

- `showDetails`, "Show details"
  - was: Voir Détails
  - now: Détails de la série
  - why: A heading over a series' details, written as the command "see details"
- `goLive`, "Go live"
  - was: Direct
  - now: Revenir au direct
  - why: A button, written as the state "live", the same word as the badge LIVE ("DIRECT")

## ગુજરાતી (`app_gu.arb`): 8

- `resume`, "Resume"
  - was: ફરી શરૂ કરો
  - now: ચાલુ રાખો
  - why: ફરી શરૂ કરો is "start again", the words of the button beside it, Start Over (ફરીથી શરૂ કરો): a person who wants to go on loses their place
- `doubleTapToSeek`, "Double tap to seek"
  - was: શોધવા માટે બે વાર ટેપ કરો
  - now: આગળ-પાછળ જવા માટે બે વાર ટેપ કરો
  - why: શોધવા માટે is "to search", not a jump in the film
- `swipeToSeek`, "Swipe to seek"
  - was: શોધવા માટે સ્વાઇપ કરો
  - now: આગળ-પાછળ જવા માટે સ્વાઇપ કરો
  - why: શોધવા માટે is "to search", not a jump in the film
- `showDetails`, "Show details"
  - was: વિગતો બતાવો
  - now: શોની વિગતો
  - why: A heading, written as the command "show the details"; its pair Movie Details is ફિલ્મની વિગતો
- `dismiss`, "Dismiss"
  - was: રદ કરો
  - now: બંધ કરો
  - why: રદ કરો is the word of the button Cancel; nothing is cancelled here, a message goes away
- `anime`, "Anime"
  - was: એનાઇમ
  - now: એનિમે
  - why: Says "anaim"; Explore Anime has એનિમે
- `playerForwardSeconds`, "{count, plural, =1{Forward {count} second} other{Forward {count} seconds}}"
  - was: {count, plural, =1{1 સેકન્ડ આગળ જાઓ} other{{count} સેકન્ડ આગળ જાઓ}}
  - now: {count, plural, =1{{count} સેકન્ડ આગળ} other{{count} સેકન્ડ આગળ}}
  - why: A screen reader says it after the player has jumped, and "જાઓ" is a command to the listener
- `playerRewindSeconds`, "{count, plural, =1{Rewind {count} second} other{Rewind {count} seconds}}"
  - was: {count, plural, =1{1 સેકન્ડ પાછળ જાઓ} other{{count} સેકન્ડ પાછળ જાઓ}}
  - now: {count, plural, =1{{count} સેકન્ડ પાછળ} other{{count} સેકન્ડ પાછળ}}
  - why: A screen reader says it after the player has jumped, and "જાઓ" is a command to the listener

## עברית (`app_he.arb`): 5

- `doubleTapToSeek`, "Double tap to seek"
  - was: הקשה כפולה לחיפוש
  - now: הקשה כפולה להרצה
  - why: חיפוש is a search, not a jump in the film
- `swipeToSeek`, "Swipe to seek"
  - was: החלק לחיפוש
  - now: החלקה להרצה
  - why: חיפוש is a search, not a jump in the film
- `seekDuration`, "Seek duration"
  - was: משך חיפוש
  - now: משך ההרצה
  - why: חיפוש is a search, not a jump in the film
- `playEpisodeOnly`, "{label} E{episode}"
  - was: {label} E{episode}
  - now: {label} פ{episode}
  - why: The Latin E was left, beside ע and פ in `playEpisode`
- `showDetails`, "Show details"
  - was: צפה בפרטים
  - now: פרטי סדרה
  - why: A heading, written as the command "view the details"

## Hrvatski (`app_hr.arb`): 7

- `doubleTapToSeek`, "Double tap to seek"
  - was: Dvaput dodirnite za traženje
  - now: Dvaput dodirnite za premotavanje
  - why: "traženje" is a search, not a jump in the film
- `swipeToSeek`, "Swipe to seek"
  - was: Povucite za traženje
  - now: Povucite za premotavanje
  - why: "traženje" is a search, not a jump in the film
- `seekDuration`, "Seek duration"
  - was: Trajanje traženja
  - now: Duljina premotavanja
  - why: "Trajanje traženja" reads as how long a search takes
- `kannada`, "Kannada (ಕನ್ನಡ)"
  - was: Kanada
  - now: Kannada
  - why: "Kanada" is the country Canada; this is the language Kannada
- `textColor`, "Text color"
  - was: Boja tekstu
  - now: Boja teksta
  - why: "tekstu" is the wrong case ending (dative); 2.9.0 has "Boja pozadine" beside it
- `showDetails`, "Show details"
  - was: Prikaži detalje
  - now: Detalji o seriji
  - why: A heading over a series' details, written as the command "show the details"; the film's says "Detalji"
- `goLive`, "Go live"
  - was: Uživo
  - now: Idi na uživo
  - why: A button that jumps to the live edge, written as the state "Uživo", the same word as the badge LIVE ("UŽIVO"); `playerGoLive` says it as an action

## Magyar (`app_hu.arb`): 8

- `doubleTapToSeek`, "Double tap to seek"
  - was: Dupla koppintás a kereséshez
  - now: Dupla koppintás a tekeréshez
  - why: "keresés" is a search for something, here and on the Search page; a jump in the film is "tekerés"
- `swipeToSeek`, "Swipe to seek"
  - was: Csúsztatás a kereséshez
  - now: Csúsztatás a tekeréshez
  - why: "keresés" is a search, not a jump in the film
- `seekDuration`, "Seek duration"
  - was: Keresési időtartam
  - now: Tekerés hossza
  - why: "Keresési időtartam" is how long a search takes; it is how far a jump goes
- `tracks`, "Tracks"
  - was: Számok
  - now: Sávok
  - why: "Számok" are numbers or songs; the tracks of a film are "sávok", as "Hangsávok" beside it says
- `showDetails`, "Show details"
  - was: Részletek mutatása
  - now: Sorozat részletei
  - why: A heading over the details of a series, written as the command "show the details"; the one for a film is "Részletek"
- `goLive`, "Go live"
  - was: Élő adás
  - now: Ugrás az élő adáshoz
  - why: A button that jumps to the live edge, written as "live broadcast"; `playerGoLive` says it as an action
- `tagline`, "Tagline"
  - was: Slogan
  - now: Szlogen
  - why: "Slogan" is English; the Hungarian word is written "szlogen"
- `options`, "Options"
  - was: Beállítások
  - now: Lehetőségek
  - why: The player's Options and the page Settings were both "Beállítások"

## Bahasa Indonesia (`app_id.arb`): 7

- `doubleTapToSeek`, "Double tap to seek"
  - was: Ketuk Dua Kali untuk Mencari
  - now: Ketuk Dua Kali untuk Maju/Mundur
  - why: "mencari" is to look something up, the word of the Search page; seek moves in the film
- `swipeToSeek`, "Swipe to seek"
  - was: Geser untuk Mencari
  - now: Geser untuk Maju/Mundur
  - why: "mencari" is to look something up, the word of the Search page; seek moves in the film
- `rotate`, "Rotate"
  - was: Putar
  - now: Putar Layar
  - why: "Putar" is also the Play button, in the same player
- `showRotate`, "Rotate button"
  - was: Tombol putar
  - now: Tombol putar layar
  - why: Reads as "play button"; "putar" is the word for Play
- `showDetails`, "Show details"
  - was: Lihat Detail
  - now: Detail Serial
  - why: A heading over a series' details, written as the command "view details"
- `goLive`, "Go live"
  - was: Siaran Langsung
  - now: Ke Siaran Langsung
  - why: A button, written as the state "live broadcast"
- `playLocalVideoSubtitle`, "Play any video from device"
  - was: Putar video apapun dari perangkat
  - now: Putar video apa pun dari perangkat
  - why: "apa pun" is two words

## Italiano (`app_it.arb`): 3

- `doubleTapToSeek`, "Double tap to seek"
  - was: Doppio tocco per cercare
  - now: Doppio tocco per andare avanti o indietro
  - why: "cercare" is to search; seek is a jump in the film
- `swipeToSeek`, "Swipe to seek"
  - was: Scorri per cercare
  - now: Scorri per andare avanti o indietro
  - why: "cercare" is to search; seek is a jump in the film
- `showDetails`, "Show details"
  - was: Mostra Dettagli
  - now: Dettagli Serie
  - why: A heading over a series' details, written as the command "show details"

## 日本語 (`app_ja.arb`): 3

- `lastWatched`, "Last watched"
  - was: 後の視聴
  - now: 最後に視聴
  - why: 「後の視聴」 has lost its 最 ("last"): as it stands it says "the watching afterwards"
- `showDetails`, "Show details"
  - was: 詳細を表示
  - now: シリーズの詳細
  - why: A heading over a series' details, written as the command "show the details" and the same words as the button View Details; the film's says 映画の詳細
- `stats`, "Stats"
  - was: ステータス
  - now: 統計情報
  - why: ステータス is "status", the word that stands for Status; the player's Stats are numbers about the playback

## Latviešu (`app_lv.arb`): 4

- `doubleTapToSeek`, "Double tap to seek"
  - was: Dubultskāriens, lai meklētu
  - now: Dubultskāriens, lai pārtītu
  - why: "meklētu" is a search, not a jump in the film
- `swipeToSeek`, "Swipe to seek"
  - was: Pārvilkt, lai meklētu
  - now: Pārvilkt, lai pārtītu
  - why: "meklētu" is a search, not a jump in the film
- `seekDuration`, "Seek duration"
  - was: Meklēšanas ilgums
  - now: Pārtīšanas ilgums
  - why: "Meklēšanas ilgums" reads as how long a search takes
- `showDetails`, "Show details"
  - was: Skatīt detaļas
  - now: Informācija par seriālu
  - why: A heading over a series' details, written as the command "view the details"

## Македонски (`app_mk.arb`): 10

- `clearAll`, "Clear all"
  - was: Исчисти сè
  - now: Исчисти сѐ
  - why: A Latin è (U+00E8) inside a Cyrillic word; the Macedonian letter is ѐ (U+0450)
- `noDownloadsYet`, "No downloads yet"
  - was: Сè уште нема преземања
  - now: Сѐ уште нема преземања
  - why: A Latin è (U+00E8) inside a Cyrillic word; the Macedonian letter is ѐ (U+0450)
- `deleteAll`, "Delete all"
  - was: Избриши сè
  - now: Избриши сѐ
  - why: A Latin è (U+00E8) inside a Cyrillic word; the Macedonian letter is ѐ (U+0450)
- `playEpisodeOnly`, "{label} E{episode}"
  - was: {label} E{episode}
  - now: {label} Е{episode}
  - why: The Latin E was left, beside the Cyrillic С and Е in `playEpisode`
- `kannada`, "Kannada (ಕನ್ನಡ)"
  - was: Канада
  - now: Каннада
  - why: "Канада" is the country Canada; the language has two н
- `doubleTapToSeek`, "Double tap to seek"
  - was: Двојно допирање за пребарување
  - now: Двојно допирање за премотување
  - why: "пребарување" is a search; in the player this goes to another place in the film
- `swipeToSeek`, "Swipe to seek"
  - was: Повлекување за пребарување
  - now: Повлекување за премотување
  - why: "пребарување" is a search; in the player this goes to another place in the film
- `seekDuration`, "Seek duration"
  - was: Времетраење на пребарувањето
  - now: Чекор на премотување
  - why: "Времетраење на пребарувањето" says how long a search takes; it is how far one jump goes
- `showDetails`, "Show details"
  - was: Види детали
  - now: Детали за серијата
  - why: A heading over a series' details, written as the command "see the details", letter for letter the button `viewDetails`; the film's says "Детали за филмот"
- `goToExtensions`, "Go to Extensions"
  - was: Оди до додатоци
  - now: Оди до екстензии
  - why: The page is "Екстензии" everywhere else; "додатоци" are Stremio's add-ons, another page

## മലയാളം (`app_ml.arb`): 5

- `dohProvider`, "DoH provider"
  - was: DoH فراهم کننده
  - now: DoH ദാതാവ്
  - why: The last two words are Persian (فراهم کننده)
- `anime`, "Anime"
  - was: ആനിമേഷൻ
  - now: അനിമേ
  - why: ആനിമേഷൻ is animation of any kind, a cartoon too; exploreAnime (9) has അനിമേ
- `showDetails`, "Show details"
  - was: വിരങ്ങൾ കാണിക്കുക
  - now: ഷോ വിവരങ്ങൾ
  - why: A heading, written as the command "show the details", with a letter missing in വിരങ്ങൾ; its pair Movie Details is സിനിമ വിവരങ്ങൾ
- `paused`, "Paused"
  - was: നിർത്തലാക്കി
  - now: താൽക്കാലികമായി നിർത്തി
  - why: നിർത്തലാക്കി is "abolished, discontinued"; downloadPaused has താൽക്കാലികമായി നിർത്തി
- `unknown`, "Unknown"
  - was: അജ്ഞതം
  - now: അജ്ഞാതം
  - why: അജ്ഞതം is no word, the vowel sign ാ is missing

## मराठी (`app_mr.arb`): 8

- `resume`, "Resume"
  - was: पुन्हा सुरू करा
  - now: सुरू ठेवा
  - why: पुन्हा सुरू करा is "start again", the very words of the button beside it, Start Over: a person who wants to go on loses their place
- `doubleTapToSeek`, "Double tap to seek"
  - was: शोधण्यासाठी दोनदा टॅप करा
  - now: पुढे-मागे जाण्यासाठी दोनदा टॅप करा
  - why: शोधण्यासाठी is "to search", not a jump in the film
- `swipeToSeek`, "Swipe to seek"
  - was: शोधण्यासाठी स्वाइप करा
  - now: पुढे-मागे जाण्यासाठी स्वाइप करा
  - why: शोधण्यासाठी is "to search", not a jump in the film
- `seekDuration`, "Seek duration"
  - was: शोध कालावधी
  - now: पुढे-मागे जाण्याचा कालावधी
  - why: शोध कालावधी is "length of the search"; it sets how far one jump goes
- `showDetails`, "Show details"
  - was: तपशील पहा
  - now: शो तपशील
  - why: A heading, written as the command "see the details", the same words as the button View Details; its pair Movie Details is चित्रपट तपशील
- `anime`, "Anime"
  - was: अ‍ॅनिम
  - now: ॲनिमे
  - why: The last letter is missing; Explore Anime has अ‍ॅनिमे
- `playerForwardSeconds`, "{count, plural, =1{Forward {count} second} other{Forward {count} seconds}}"
  - was: {count, plural, =1{1 सेकंद पुढे जा} other{{count} सेकंद पुढे जा}}
  - now: {count, plural, =1{1 सेकंद पुढे} other{{count} सेकंद पुढे}}
  - why: A screen reader says it after the player has jumped, and "जा" is a command to the listener
- `playerRewindSeconds`, "{count, plural, =1{Rewind {count} second} other{Rewind {count} seconds}}"
  - was: {count, plural, =1{1 सेकंद मागे जा} other{{count} सेकंद मागे जा}}
  - now: {count, plural, =1{1 सेकंद मागे} other{{count} सेकंद मागे}}
  - why: A screen reader says it after the player has jumped, and "जा" is a command to the listener

## Nederlands (`app_nl.arb`): 3

- `leftGesture`, "Left gesture"
  - was: Lings gebaar
  - now: Links gebaar
  - why: "Lings" is no word; beside "Rechts gebaar"
- `showDetails`, "Show details"
  - was: Details tonen
  - now: Seriedetails
  - why: A heading over the details of a series, written as the command "show details"
- `resetToDefault`, "Reset to default"
  - was: Standaardinstellingen
  - now: Standaardinstellingen herstellen
  - why: The button that resets, written as a heading: "default settings"

## ਪੰਜਾਬੀ (`app_pa.arb`): 5

- `resume`, "Resume"
  - was: ਦੁਬਾਰਾ ਸ਼ੁਰੂ ਕਰੋ
  - now: ਜਾਰੀ ਰੱਖੋ
  - why: ਦੁਬਾਰਾ ਸ਼ੁਰੂ ਕਰੋ is "start again", the very words of the button beside it, Start Over: a person who wants to go on loses their place
- `showDetails`, "Show details"
  - was: ਵੇਰਵੇ ਦਿਖਾਓ
  - now: ਸ਼ੋਅ ਦੇ ਵੇਰਵੇ
  - why: A heading, written as the command "show the details"; its pair Movie Details is ਫ਼ਿਲਮ ਦੇ ਵੇਰਵੇ
- `explore`, "Explore"
  - was: ਖੋਜੋ
  - now: ਐਕਸਪਲੋਰ
  - why: ਖੋਜੋ is "search!", one vowel sign away from the tab beside it, ਖੋਜ (Search)
- `playerForwardSeconds`, "{count, plural, =1{Forward {count} second} other{Forward {count} seconds}}"
  - was: {count, plural, =1{1 ਸਕਿੰਟ ਅੱਗੇ ਜਾਓ} other{{count} ਸਕਿੰਟ ਅੱਗੇ ਜਾਓ}}
  - now: {count, plural, =1{{count} ਸਕਿੰਟ ਅੱਗੇ} other{{count} ਸਕਿੰਟ ਅੱਗੇ}}
  - why: A screen reader says it after the player has jumped, and "ਜਾਓ" is a command to the listener
- `playerRewindSeconds`, "{count, plural, =1{Rewind {count} second} other{Rewind {count} seconds}}"
  - was: {count, plural, =1{1 ਸਕਿੰਟ ਪਿੱਛੇ ਜਾਓ} other{{count} ਸਕਿੰਟ ਪਿੱਛੇ ਜਾਓ}}
  - now: {count, plural, =1{{count} ਸਕਿੰਟ ਪਿੱਛੇ} other{{count} ਸਕਿੰਟ ਪਿੱਛੇ}}
  - why: A screen reader says it after the player has jumped, and "ਜਾਓ" is a command to the listener

## Polski (`app_pl.arb`): 3

- `confirmClearHistory`, "Are you sure you want to remove all items from your watch history?"
  - was: Wyczuścić historię?
  - now: Wyczyścić historię?
  - why: "Wyczuścić" is no word: u for y
- `showDetails`, "Show details"
  - was: Pokaż szczegóły
  - now: Szczegóły serialu
  - why: A heading over the details of a series, written as the button "Pokaż szczegóły" (viewDetails); the one for a film is "Szczegóły"
- `skipOutro`, "Skip outro"
  - was: Pomiń napisy
  - now: Pomiń napisy końcowe
  - why: "napisy" alone are the subtitles everywhere in this player, so the button reads as "skip the subtitles"

## Português (`app_pt.arb`): 2

- `password`, "Password"
  - was: Senha
  - now: Palavra-passe
  - why: Brazilian "Senha"; the new texts beside it say "palavra-passe"
- `showDetails`, "Show details"
  - was: Ver Detalhes
  - now: Detalhes da série
  - why: A heading over a series' details, written as the command "view details"

## Português (Brasil) (`app_pt_BR.arb`): 2

- `viewLogs`, "View logs"
  - was: Ver registos
  - now: Ver registros
  - why: "registos" is the European Portuguese word; Brazil writes "registros"
- `showDetails`, "Show details"
  - was: Ver Detalhes
  - now: Detalhes da série
  - why: A heading over a series' details, written as the command "view details"

## Română (`app_ro.arb`): 2

- `showDetails`, "Show details"
  - was: Vezi detalii
  - now: Detalii serial
  - why: A heading over a series' details, written as the command "see the details", the same words as the button viewDetails; the one for a film is "Detalii"
- `goLive`, "Go live"
  - was: Direct
  - now: Mergi la live
  - why: A button that jumps to the live edge, written as the state "live" ("Direct"); `playerGoLive` says it as a command, "Mergi la live"

## Русский (`app_ru.arb`): 3

- `playEpisodeOnly`, "{label} E{episode}"
  - was: {label} E{episode}
  - now: {label} Э{episode}
  - why: The Latin E was left, beside С and Э in `playEpisode`
- `showDetails`, "Show details"
  - was: Показать детали
  - now: О сериале
  - why: A heading over a series' details, written as the command "show the details"; the film's says "О фильме"
- `fit`, "Fit"
  - was: Заполнение
  - now: Вписать
  - why: "Заполнение" is to fill the screen, which cuts the picture off; Fit shows the whole picture inside the screen

## Svenska (`app_sv.arb`): 3

- `addRepository`, "Add repository"
  - was: Lägg till källa
  - now: Lägg till tilläggskälla
  - why: "källa" is the app's word for a source of a film; here it is a repository, a list of extensions
- `repositories`, "Repositories"
  - was: Utvecklingskataloger
  - now: Tilläggskällor
  - why: "Utvecklingskataloger" are directories for developers, and "katalog" is the catalog of an add-on; it is the heading over the repositories
- `showDetails`, "Show details"
  - was: Visa detaljer
  - now: Serieinformation
  - why: A heading over the details of a series, written as the command "show the details", the same words as the button viewDetails; the one for a film is "Filminformation"

## தமிழ் (`app_ta.arb`): 12

- `doubleTapToSeek`, "Double tap to seek"
  - was: தேடுவதற்கு இருமுறை தட்டவும்
  - now: முன்/பின் செல்ல இருமுறை தட்டவும்
  - why: தேடுவதற்கு is "to search", not a jump in the film
- `swipeToSeek`, "Swipe to seek"
  - was: தேடுவதற்கு ஸ்வைப் செய்யவும்
  - now: முன்/பின் செல்ல ஸ்வைப் செய்யவும்
  - why: தேடுவதற்கு is "to search", not a jump in the film
- `seekDuration`, "Seek duration"
  - was: தேடுதல் கால அளவு
  - now: தாவும் நேரம்
  - why: தேடுதல் is "searching": it says how long a search takes
- `bookmarks`, "Bookmarks"
  - was: புத்தகக்க்குறிகள்
  - now: புத்தகக்குறிகள்
  - why: The letter க் is written twice (க்க்)
- `showDetails`, "Show details"
  - was: விவரங்களைக் காட்டு
  - now: தொடர் விவரங்கள்
  - why: A heading, written as the command "show the details"; its pair Movie Details is திரைப்பட விவரங்கள்
- `playing`, "Playing"
  - was: ஒளிர்கிறது
  - now: பிளே ஆகிறது
  - why: ஒளிர்கிறது is "is glowing", as a lamp does
- `anime`, "Anime"
  - was: அனிம்
  - now: அனிமே
  - why: It read "anim"; everywhere else the app writes அனிமே
- `diagnostics`, "Diagnostics"
  - was: கண்டறிதல் (Diagnostics)
  - now: பிழை கண்டறிதல்
  - why: The English word was left in brackets; without it the word alone would only say "finding"
- `popularMovies`, "Popular movies"
  - was: பிரபலமான திரைப்படங்கள்
  - now: பிரபல திரைப்படங்கள்
  - why: It ended in … over its row on a phone; பிரபல is the usual shorter form
- `popularTVShows`, "Popular TV shows"
  - was: பிரபலமான தொலைக்காட்சி நிகழ்ச்சிகள்
  - now: பிரபல டிவி நிகழ்ச்சிகள்
  - why: It ended in … over its row on a phone; டிவி is the usual shorter form, as in `liveStreams`
- `newTVShows`, "New TV shows"
  - was: புதிய தொலைக்காட்சி நிகழ்ச்சிகள்
  - now: புதிய டிவி நிகழ்ச்சிகள்
  - why: It ended in … over its row on a phone; டிவி is the usual shorter form, as in `liveStreams`
- `featuredTVShows`, "Featured TV shows"
  - was: சிறப்புத் தொலைக்காட்சி நிகழ்ச்சிகள்
  - now: சிறப்பு டிவி நிகழ்ச்சிகள்
  - why: It ended in … over its row on a phone; டிவி is the usual shorter form, as in `liveStreams`

## తెలుగు (`app_te.arb`): 3

- `showDetails`, "Show details"
  - was: వివరాలను చూపించు
  - now: షో వివరాలు
  - why: A heading, written as the command "show the details"; its pair Movie Details is సినిమా వివరాలు
- `anyNoPreference`, "Any (no preference)"
  - was: ఎటువంటి ప్రాధాನ್ಯత లేదు
  - now: ఎటువంటి ప్రాధాన్యత లేదు
  - why: ನ್ಯ inside the word is in Kannada letters
- `viewLogsSubtitle`, "View application activity & errors"
  - was: అప్లి케షన్ కార్యకలాపాలు మరియు లోపాలను చూడండి
  - now: అప్లికేషన్ కార్యకలాపాలు మరియు లోపాలను చూడండి
  - why: A Korean syllable stands inside అప్లికేషన్

## Türkçe (`app_tr.arb`): 5

- `videoAlreadyDownloadedPrompt`, "This video is already downloaded. What would you like to do?"
  - was: Bu video zaten indirildi. Ne yapmak appliesiniz?
  - now: Bu video zaten indirildi. Ne yapmak istersiniz?
  - why: "appliesiniz" is no Turkish word: an English "applies" got into "istersiniz"
- `streamTorrent`, "Stream torrent"
  - was: Torrent yayınla
  - now: Torrent oynat
  - why: "yayınla" is to publish or broadcast: the button reads as uploading a torrent
- `showDetails`, "Show details"
  - was: Detayları Göster
  - now: Dizi Detayları
  - why: A heading over a series' details, written as the command "show the details"; the film's says "Film Detayları"
- `playerForwardSeconds`, "{count, plural, =1{Forward {count} second} other{Forward {count} seconds}}"
  - was: {count, plural, =1{1 saniye ileri sar} other{{count} saniye ileri sar}}
  - now: {count, plural, =1{1 saniye ileri} other{{count} saniye ileri}}
  - why: A screen reader says it after the player has jumped, and "sar" is a command to the listener
- `playerRewindSeconds`, "{count, plural, =1{Rewind {count} second} other{Rewind {count} seconds}}"
  - was: {count, plural, =1{1 saniye geri sar} other{{count} saniye geri sar}}
  - now: {count, plural, =1{1 saniye geri} other{{count} saniye geri}}
  - why: A screen reader says it after the player has jumped, and "sar" is a command to the listener

## Українська (`app_uk.arb`): 4

- `goToExtensions`, "Go to Extensions"
  - was: Перейти да розширень
  - now: Перейти до розширень
  - why: "да" is a slip for "до" (to)
- `playEpisodeOnly`, "{label} E{episode}"
  - was: {label} E{episode}
  - now: {label} Е{episode}
  - why: The Latin E was left, beside the Cyrillic С and Е in `playEpisode`
- `showDetails`, "Show details"
  - was: Показати деталі
  - now: Про серіал
  - why: A heading over a series' details, written as the command "show the details"; the film's says "Про фільм"
- `fit`, "Fit"
  - was: Заповнення
  - now: Вписати
  - why: "Заповнення" is to fill the screen, which cuts the picture off; Fit shows the whole picture inside the screen

## اردو (`app_ur.arb`): 14

- `doubleTapToSeek`, "Double tap to seek"
  - was: تلاش کرنے کے لئے دو بار تھپتھپائیں
  - now: آگے پیچھے جانے کے لیے دو بار تھپتھپائیں
  - why: تلاش is a search, not a jump in the film
- `swipeToSeek`, "Swipe to seek"
  - was: تلاش کرنے کے لئے سوائپ کریں
  - now: آگے پیچھے جانے کے لیے سوائپ کریں
  - why: تلاش is a search, not a jump in the film
- `seekDuration`, "Seek duration"
  - was: تلاش کا دورانیہ
  - now: آگے پیچھے جانے کا دورانیہ
  - why: تلاش is a search, not a jump in the film
- `resume`, "Resume"
  - was: دوبارہ شروع کریں
  - now: جاری رکھیں
  - why: The same words as Start Over
- `startOver`, "Start over"
  - was: دوبارہ شروع کریں
  - now: شروع سے چلائیں
  - why: The same words as Resume
- `brightness`, "Brightness"
  - was: رائٹنس
  - now: برائٹنس
  - why: A letter was missing
- `showDetails`, "Show details"
  - was: تفصیلات دکھائیں
  - now: شو کی تفصیلات
  - why: A heading, written as the command "show the details"
- `extensions`, "Extensions"
  - was: ایکٹینشنز
  - now: ایکسٹینشنز
  - why: A letter was missing in "extension"
- `manageExtensions`, "Manage extensions"
  - was: ایکٹینشنز کا انتظام کریں
  - now: ایکسٹینشنز کا انتظام کریں
  - why: A letter was missing in "extension"
- `resetDataKeepExtensions`, "Reset data (keep extensions)"
  - was: ڈیٹا ری سیٹ کریں (ایکٹینشنز رکھیں)
  - now: ڈیٹا ری سیٹ کریں (ایکسٹینشنز رکھیں)
  - why: A letter was missing in "extension"
- `factoryResetSubtitle`, "Delete all data, settings, and extensions"
  - was: تمام ڈیٹا، ترتیبات، اور ایکٹینشنز ختم کریں
  - now: تمام ڈیٹا، ترتیبات، اور ایکسٹینشنز ختم کریں
  - why: A letter was missing in "extension"
- `sub`, "Sub"
  - was: سب
  - now: سب ٹائٹل
  - why: "سب" is "all", the very word of the app's All
- `playerForwardSeconds`, "{count, plural, =1{Forward {count} second} other{Forward {count} seconds}}"
  - was: {count, plural, =1{1 سیکنڈ آگے جائیں} other{{count} سیکنڈ آگے جائیں}}
  - now: {count, plural, =1{1 سیکنڈ آگے} other{{count} سیکنڈ آگے}}
  - why: A screen reader says it after the player has jumped, and "جائیں" is a command to the listener
- `playerRewindSeconds`, "{count, plural, =1{Rewind {count} second} other{Rewind {count} seconds}}"
  - was: {count, plural, =1{1 سیکنڈ پیچھے جائیں} other{{count} سیکنڈ پیچھے جائیں}}
  - now: {count, plural, =1{1 سیکنڈ پیچھے} other{{count} سیکنڈ پیچھے}}
  - why: A screen reader says it after the player has jumped, and "جائیں" is a command to the listener

## Tiếng Việt (`app_vi.arb`): 3

- `playEpisodeOnly`, "{label} E{episode}"
  - was: {label} E{episode}
  - now: {label} T{episode}
  - why: The English E was left, beside M and T in `playEpisode`
- `tracks`, "Tracks"
  - was: Kênh
  - now: Âm thanh & phụ đề
  - why: "Kênh" alone is a TV channel, in a player that plays live channels too
- `showDetails`, "Show details"
  - was: Hiển thị chi tiết
  - now: Chi tiết phim bộ
  - why: A heading over a series' details, written as the command "show the details"

## 简体中文 (`app_zh.arb`): 2

- `zoom`, "Zoom"
  - was: 缩放
  - now: 填充
  - why: Resize is 缩放 as well, so the player shows "缩放：缩放"; Zoom fills the screen and cuts the edges off, which players call 填充
- `showDetails`, "Show details"
  - was: 查看详情
  - now: 剧集详情
  - why: A heading over a series' details, written as the command "view details", and the same words as View Details; the film's says 电影详情

## 繁體中文 (`app_zh_Hant.arb`): 23

- `rightGesture`, "Right gesture"
  - was: 右側手势
  - now: 右側手勢
  - why: 势 is a simplified letter
- `content`, "Content"
  - was: 内容
  - now: 內容
  - why: 内 is the simplified form of 內
- `mobileQualityPreference`, "Mobile quality preference"
  - was: 移动网络视频质量偏好
  - now: 行動網路畫質偏好
  - why: Still in simplified Chinese; Quality is 畫質, mobile data 行動網路
- `anyNoPreference`, "Any (no preference)"
  - was: 不限（无偏好）
  - now: 不限（無偏好）
  - why: 无 is a simplified letter
- `connectionFailed`, "Connection failed"
  - was: 连接失败
  - now: 連線失敗
  - why: Still in simplified Chinese
- `username`, "Username"
  - was: 用户名
  - now: 使用者名稱
  - why: Still in simplified Chinese
- `password`, "Password"
  - was: 密码
  - now: 密碼
  - why: Still in simplified Chinese
- `apiKey`, "API key"
  - was: API 密钥
  - now: API 金鑰
  - why: Still in simplified Chinese; a key is 金鑰 in Taiwan
- `email`, "Email"
  - was: 电子邮箱
  - now: 電子郵件
  - why: Still in simplified Chinese
- `openSubtitlesAuthSubtitle`, "Enter your account credentials for higher limits and ad-free subtitles."
  - was: 输入您的账户凭据以获得更高限制和无广告字幕。
  - now: 輸入您的帳戶登入資訊，即可獲得更高的使用額度和無廣告字幕。
  - why: Still in simplified Chinese
- `subDlAuthSubtitle`, "Enter your SubDL API key directly, or fetch it using your account credentials below."
  - was: 直接输入您的 SubDL API 密钥，或者在下方使用您的账户凭据获取。
  - now: 直接輸入您的 SubDL API 金鑰，或在下方使用您的帳戶登入資訊取得。
  - why: Still in simplified Chinese
- `subSourceAuthSubtitle`, "SubSource works out-of-the-box, but you can add a personal official API key to override the default for better reliability."
  - was: SubSource 开箱即用，但您可以添加个人官方 API 密钥以提高可靠性。
  - now: SubSource 無需設定即可使用，但您可以加入自己的官方 API 金鑰來取代預設金鑰，以提高可靠性。
  - why: Still in simplified Chinese
- `keepSourcesOriginalOrder`, "Keep sources in original order"
  - was: 保持来源原始顺序
  - now: 保持來源的原始順序
  - why: Still in simplified Chinese
- `openLink`, "Open link"
  - was: 打开链接
  - now: 開啟連結
  - why: Still in simplified Chinese
- `diagnostics`, "Diagnostics"
  - was: 诊断
  - now: 診斷
  - why: Still in simplified Chinese
- `viewLogs`, "View logs"
  - was: 查看日志
  - now: 查看記錄
  - why: 日志 is the simplified word (志 for 誌; both letters exist in traditional Chinese, so no tool finds it); a log is 記錄
- `viewLogsSubtitle`, "View application activity & errors"
  - was: 查看应用程序活动和错误
  - now: 查看應用程式活動與錯誤
  - why: Still in simplified Chinese
- `zoom`, "Zoom"
  - was: 縮放
  - now: 填滿
  - why: Resize is 縮放 as well, so the player shows "縮放：縮放"; Zoom fills the screen and cuts the edges off
- `showDetails`, "Show details"
  - was: 查看詳情
  - now: 影集詳情
  - why: A heading over the details of a series, written as the command "view details", and the same words as View Details; the film says 電影詳情
- `local`, "Local"
  - was: 區域
  - now: 本機
  - why: 區域 is "area, region"; what is on the device is 本機
- `playLocalVideo`, "Play local video file"
  - was: 播放區域影片
  - now: 播放本機影片
  - why: 區域影片 is "video of a region"
- `streamTorrentSubtitle`, "Select a local torrent file to play"
  - was: 選擇區域種子檔案播放
  - now: 選擇本機種子檔案播放
  - why: 區域種子檔案 is "torrent file of a region"
- `developerOptionsSubtitle`, "Debug tools & local play"
  - was: 偵錯工具與區域播放
  - now: 偵錯工具與本機播放
  - why: 區域播放 is "playing by region"
