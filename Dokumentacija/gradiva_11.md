# Učna gradiva · preizkus zapiskov

V podnalogah #51, #53, #55 in #57 so zajeti lokalna hramba, knjižnica, dodajanje, branje in odstranjevanje zapiskov. Povezavo lahko shraniš kot besedilo. Priloge so del naslednje podnaloge 11f.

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

## Hramba in omejitve

Zapiski ostanejo v [lokalni bazi SQLite](podatkovna_baza.md) tudi po ponovnem zagonu. Sinhronizacija predmetov prek Firestore ne prenese njihovih zapiskov na drugo napravo. Vsebina se ne pošilja v analizo z umetno inteligenco. Potrjenega izbrisa zapiska ni mogoče razveljaviti.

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
