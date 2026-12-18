# Učna gradiva · preizkus zapiskov

V podnalogah #51, #53, #55 in #57 so zajeti lokalna hramba, knjižnica, dodajanje, branje in odstranjevanje zapiskov. Povezavo lahko shraniš kot besedilo. Na Androidu lahko poleg zapiskov pri predmetu shraniš tudi dokumente in slike (11f).

## Predogled kviza pri predmetu

Na zavihku **Predmeti** se dotakni imena predmeta. Odprejo se samo njegova gradiva. **Preizkusi znanje** odpre predogled z imenom predmeta, **Nazaj na gradiva** pa te vrne na isti predmet. Za urejanje predmeta uporabi meni s tremi pikami in izberi **Uredi**.

Prek **Napredek → Kviz iz gradiva** je še vedno dostopen splošni predogled s povezavo do celotne knjižnice. Predogleda ne ustvarjata vprašanj ali rezultatov. **Reši kratek kviz** ostaja ločen kviz za vajo.

## Ročni preizkus na telefonu

Uporabi dva poskusna predmeta. Odstrani le zapisek, ki ga ustvariš za ta preizkus.

| Korak | Pričakovani rezultat |
| --- | --- |
| Na zavihku **Predmeti** odpri **Učna gradiva**. | Pri vsakem aktivnem predmetu sta prikazana ime in število gradiv. Pri praznem predmetu se izpiše »Še ni gradiv.« |
| Pri prvem predmetu izberi **Dodaj zapisek**. Vnesi samo presledke in izberi **Shrani**. | Obrazec opozori na manjkajoč naslov in vsebino. |
| Shrani dva zapiska z enakim naslovom in različno vsebino. Pri drugem predmetu dodaj še en zapisek. | Vsak zapis je prikazan le pri svojem predmetu. Dotik naslova razkrije vsebino. |
| Pod prvim zapiskom izberi **Odstrani gradivo** in nato **Prekliči**. | Oba zapiska ostaneta dostopna. |
| Preveri vsebino prvega zapiska, ponovi odstranitev in jo potrdi. Zapri aplikacijo in jo znova odpri v istem računu. | Pri prvem predmetu ostane drugi zapisek. Zapisek pri drugem predmetu je nespremenjen. |
| V meniju predmeta izberi **Arhiviraj**, preveri knjižnico in nato obnovi predmet. | Med arhiviranjem ostane viden drugi predmet. Po obnovitvi se vrne tudi zapisek prvega predmeta. |

## Preizkus prilog na Androidu

1. V **Predmeti → Učna gradiva** pri izbranem predmetu pritisni **Priloži datoteko**. Prekliči izbiro in preveri, da se število gradiv ni spremenilo.
2. Izberi dokument ali sliko. Preveri ime, odpri zapis in preveri vrsto ter velikost datoteke. Gumb **Odpri datoteko** predaja kopijo v branje zunanjemu pregledovalniku. Če ga na napravi ni, aplikacija prikaže obvestilo.
3. Znova zaženi aplikacijo in odpri prilogo. Pri odstranjevanju najprej izberi **Prekliči**, nato potrdi odstranitev. Preveri, da izvirnik ostane dostopen v sistemskem upravljalniku datotek.

Podprte končnice so PDF, DOC, DOCX, PPT, PPTX, XLS, XLSX, ODT, ODP, TXT, RTF, JPG, JPEG, PNG, WEBP in HEIC. Izbira je odvisna od sistemskega ponudnika datotek. Aplikacija zavrne prazne datoteke in datoteke, večje od 50 MB (50 × 1024 × 1024 bajtov).

## Hramba in omejitve

Zapiski in podatki o prilogah ostanejo v [lokalni bazi SQLite](podatkovna_baza.md) tudi po ponovnem zagonu. Sinhronizacija predmetov prek Firestore ne prenese njihovih zapiskov ali prilog na drugo napravo. Vsebina se ne pošilja v analizo z umetno inteligenco. Kopija datoteke je v zasebni mapi aplikacije. Potrjenega izbrisa zapiska ni mogoče razveljaviti.

## Avtomatizirani preizkusi

Po [pripravi projekta](../README.md) v korenski mapi zaženi

```sh
flutter test test/database_test.dart test/material_migration_test.dart test/materials_test.dart
flutter analyze --no-pub
flutter test --no-pub
```

- [Podatkovna baza](../test/database_test.dart) preveri omejitev po uporabniku, arhiviranje in obnovitev.
- [Migracije in ponovni zagon](../test/material_migration_test.dart) uporabljajo začasno datoteko SQLite in preverijo ohranitev podatkov.
- [Uporabniški vmesnik](../test/materials_test.dart) preveri navigacijo, razvrščanje, vnos, preklic in ponovno odstranitev po napaki.
