# Podatkovna baza StudyFlow

Dokument opisuje podatkovno bazo, kot je trenutno izvedena v kodi (naloga #23). Izvorna resnica je [`lib/services/database/app_database.dart`](../lib/services/database/app_database.dart); ob vsaki spremembi sheme posodobimo tudi ta dokument.

- **Lokalno:** SQLite (`sqflite`), datoteka `studyflow.db` na napravi. Aplikacija vse bere in piše lokalno, zato deluje brez povezave.
- **V oblaku:** Cloud Firestore, projekt `studyflow-623af`. Prijavljenemu uporabniku se predmeti, naloge in učne seje sinhronizirajo v obe smeri. Učna gradiva ostanejo na napravi.
- **Gost:** brez prijave so podatki shranjeni pod uporabnikom `guest` in se ne sinhronizirajo.

## 1. ER diagram izvedenega dela

Prvotni načrt je v [`Diagrami/er-diagram.png`](../Diagrami/er-diagram.png). Diagram prikazuje shemo različice 3. Kasnejše spremembe do različice 9 so navedene v 6. poglavju. Razlike so opisane v [poglavju 3](#3-razlike-od-prvotnega-er-diagrama).

```mermaid
erDiagram
    users ||--o{ subjects : "ima"
    users ||--o{ study_sessions : "ima"
    users ||--o| sync_state : "stanje sinhronizacije"
    subjects ||--o{ tasks : "vsebuje"
    tasks |o--o{ study_sessions : "se izvaja v"

    users {
        TEXT id PK "Firebase uid ali guest"
        TEXT email
        TEXT display_name
        INTEGER created_at
        INTEGER guest_data_decided "0|1, od v2"
    }
    subjects {
        TEXT id PK "UUID"
        TEXT user_id FK
        TEXT name "unikatno za uporabnika"
        TEXT description
        INTEGER color "ARGB"
        INTEGER archived "0|1"
        INTEGER created_at
        INTEGER updated_at
        INTEGER deleted "0|1"
        INTEGER synced_at "od v3"
    }
    tasks {
        TEXT id PK "UUID"
        TEXT subject_id FK
        TEXT title
        TEXT type "naloga|izpit|kolokvij"
        INTEGER due_at
        INTEGER priority "1-3"
        TEXT difficulty "nizka|srednja|visoka"
        INTEGER estimated_minutes
        INTEGER suggested_minutes
        INTEGER actual_minutes
        TEXT status "ni_zaceto|v_teku|opravljeno"
        INTEGER completed_at
        INTEGER updated_at
        INTEGER deleted "0|1"
        INTEGER synced_at "od v3"
    }
    study_sessions {
        TEXT id PK "UUID"
        TEXT user_id FK
        TEXT task_id FK "lahko NULL"
        INTEGER planned_start
        INTEGER planned_minutes
        INTEGER locked "0|1"
        INTEGER active_minutes
        TEXT state "nacrtovana|izvedena|izpuscena"
        INTEGER updated_at
        INTEGER deleted "0|1"
        INTEGER synced_at "od v3"
    }
    sync_state {
        TEXT user_id PK, FK
        INTEGER last_pulled "strežniški čas"
        INTEGER last_synced_at
    }
```

## 2. Tabele

Časi so shranjeni kot **milisekunde od 1. 1. 1970 v UTC** (`INTEGER`), logične vrednosti kot `0`/`1`, ker SQLite nima tipa za datum in logično vrednost. Pretvorbo naredijo modeli v `lib/models/` (`toMap`/`fromMap`).

### `users`
| Stolpec | Tip | Opis |
|---|---|---|
| `id` | TEXT, PK | Firebase uid prijavljenega uporabnika ali `guest` |
| `email`, `display_name` | TEXT | Iz Firebase Authentication |
| `created_at` | INTEGER | Kdaj je bil uporabnik prvič uporabljen na napravi |
| `guest_data_decided` | INTEGER 0/1 | Ali se je uporabnik ob prvi prijavi že odločil o podatkih gosta (#22) |

Vrstica `guest` nastane ob ustvarjenju baze. Vrstico računa ustvari `UserRepository.ensureUser` ob prijavi.

### `subjects` (predmet)
| Stolpec | Tip | Omejitve |
|---|---|---|
| `id` | TEXT, PK | UUID |
| `user_id` | TEXT, FK → `users.id` | `ON DELETE CASCADE` |
| `name` | TEXT | ne sme biti prazno; unikatno za uporabnika ne glede na velike črke (`idx_subjects_user_name`, velja le za neizbrisane) |
| `description` | TEXT | neobvezno |
| `color` | INTEGER | barva ARGB, npr. `0xFF8C9B81` |
| `archived`, `deleted` | INTEGER 0/1 | arhiviran / izbrisan |
| `created_at`, `updated_at`, `synced_at` | INTEGER | glej [sinhronizacijo](#7-sinhronizacija-s-firestore) |

### `tasks` (obveznost)
| Stolpec | Tip | Omejitve |
|---|---|---|
| `id` | TEXT, PK | UUID |
| `subject_id` | TEXT, FK → `subjects.id` | `ON DELETE CASCADE`; indeks `idx_tasks_subject` |
| `title` | TEXT | ne sme biti prazno |
| `type` | TEXT | `naloga`, `izpit`, `kolokvij` |
| `due_at` | INTEGER | rok |
| `priority` | INTEGER | 1–3 |
| `difficulty` | TEXT | `nizka`, `srednja`, `visoka` |
| `estimated_minutes`, `actual_minutes` | INTEGER | ≥ 0; `actual_minutes` se poveča ob zaključeni seji |
| `suggested_minutes` | INTEGER | neobvezno, predlog načrtovalnika |
| `status` | TEXT | `ni_zaceto`, `v_teku`, `opravljeno` |
| `completed_at` | INTEGER | nastavi se ob statusu `opravljeno` |
| `updated_at`, `deleted`, `synced_at` | INTEGER | kot pri predmetu |

Naloga nima stolpca `user_id`: lastnika določa predmet. Tako se podatek ne podvaja (glej [normalizacijo](#4-normalizacija)).

### `study_sessions` (učna seja)
| Stolpec | Tip | Omejitve |
|---|---|---|
| `id` | TEXT, PK | UUID |
| `user_id` | TEXT, FK → `users.id` | `ON DELETE CASCADE` |
| `task_id` | TEXT, FK → `tasks.id`, **lahko NULL** | `ON DELETE CASCADE`; indeks `idx_sessions_task` |
| `planned_start` | INTEGER | indeks `idx_sessions_user_start (user_id, planned_start)` za koledar in statistiko |
| `planned_minutes` | INTEGER | > 0 |
| `locked` | INTEGER 0/1 | uporabnik je sejo zaklenil v koledarju |
| `active_minutes` | INTEGER | ≥ 0, dejansko učenje |
| `state` | TEXT | `nacrtovana`, `izvedena`, `izpuscena` |
| `updated_at`, `deleted`, `synced_at` | INTEGER | kot pri predmetu |

### `sync_state`
| Stolpec | Tip | Opis |
|---|---|---|
| `user_id` | TEXT, PK, FK → `users.id` | en zapis na prijavljeni račun |
| `last_pulled` | INTEGER | največji strežniški čas (`server_updated`), do katerega so spremembe že prenesene |
| `last_synced_at` | INTEGER | čas zadnje uspešne sinhronizacije (prikaz v aplikaciji) |

### `materials` · učna gradiva (#11)

| Stolpec | Tip | Opis |
|---|---|---|
| `id` | TEXT, PK | UUID v4 |
| `subject_id` | TEXT, FK → `subjects.id` | obvezen predmet, indeks `idx_materials_subject` |
| `title`, `body` | TEXT | naslov in vsebina zapiska ali ime in opis priloge |
| `file_key` | TEXT, neobvezen | ključ lokalne kopije priloge, pri zapiskih `NULL` |
| `created_at`, `updated_at` | INTEGER | čas nastanka in zadnje spremembe |
| `synced_at` | INTEGER, neobvezen | rezervirano za sinhronizacijo |
| `deleted` | INTEGER | 1 za mehko izbrisano gradivo, sicer 0 |

`MaterialRepository` omeji dostop na aktivne predmete trenutnega uporabnika. Arhiviranje predmeta skrije njegove zapiske, obnovitev jih spet prikaže. Potrjena odstranitev po `id` nastavi `deleted = 1`, posodobi `updated_at` in počisti `synced_at`. Ob mehkem izbrisu predmeta sprožilec označi tudi njegova gradiva. Fizični izbris predmeta izbriše pripadajoče vrstice prek `ON DELETE CASCADE`.

## 3. Razlike od prvotnega ER diagrama

| Sprememba | Razlog | Naloga |
|---|---|---|
| `subjects.description` | Opis predmeta zahteva naloga upravljanja predmetov | #14 |
| `subjects.color` je `INTEGER` (ARGB) namesto `TEXT` | Flutter barvo hrani kot celo število; ni pretvarjanja iz besedila | #14 |
| `study_sessions.user_id` | Pomodoro seja brez naloge mora vseeno pripadati uporabniku | #15 |
| `study_sessions.task_id` je lahko `NULL` | Pomodoro omogoča učenje brez izbrane naloge (»Splošno učenje«) | #14 |
| `updated_at` in `deleted` v tabelah za sinhronizacijo | Sinhronizacija mora vedeti, katera različica je novejša, in izbris prenesti na druge naprave | #14 |
| `synced_at` in tabela `sync_state` | Oznaka »ni sinhronizirano« in mesto, do kod smo že prenesli | #21 |
| `users.guest_data_decided` | Ob prvi prijavi vprašamo o podatkih gosta le enkrat | #22 |
| Uporabnik `guest` | Aplikacija deluje brez prijave | #15 |
| Model `LearningSession` namesto `StudySession` | Ime `StudySession` je že uporabljal Pomodoro zaslon | #14 |

Nastavitve so v tabeli `user_settings`, gradiva v `materials`, rezultati pa v `quiz_results`. Generiranje vprašanj iz gradiv še ni vključeno.

## 4. Normalizacija

Shema je v **tretji normalni obliki**: vsak stolpec opisuje le svojo vrstico in je odvisen samo od primarnega ključa.

- Lastnik naloge ni zapisan v `tasks`, ker ga določa `subjects.user_id`. Ob prenosu predmeta v drug račun se naloge »premaknejo« same.
- Ime predmeta je le v `subjects`. Zasloni ga dobijo s stikom (`JOIN`), na primer odprte naloge na nadzorni plošči.
- Izjema po načrtu je `USER_SETTINGS.availability` (JSON): razpoložljivost je seznam oken, ki se vedno bere in shranjuje v celoti, zato ločena tabela ne bi prinesla koristi.

## 5. Pravila in operacije

- **Tuji ključi** so vklopljeni ob vsakem odprtju (`PRAGMA foreign_keys = ON`); SQLite jih ima privzeto izklopljene.
- **Mehko brisanje pri sinhronizaciji:** brisanje nastavi `deleted = 1` in posodobi `updated_at`. Vrstica ostane, da se izbris prenese v Firestore. Vse poizvedbe filtrirajo `deleted = 0`.
- **Transakcije** (vse ali nič):
  - izbris predmeta izbriše tudi njegove naloge in seje,
  - zaključena seja se shrani in prišteje minute nalogi,
  - prenos podatkov gosta v račun,
  - zapis prenesenih sprememb iz Firestore.
- **Napake baze** pretvori `guardDb` v `DataException` s slovenskim sporočilom (npr. podvojeno ime predmeta), ki ga zaslon pokaže uporabniku.
- **Repozitoriji** (`lib/services/database/`) so edino mesto s SQL. Zasloni jih dobijo prek Riverpod providerjev (`lib/providers/data_providers.dart`).

## 6. Različice sheme in migracije

| Različica | Sprememba | Naloga |
|---|---|---|
| 1 | Tabele `users`, `subjects`, `tasks`, `study_sessions` | #15 |
| 2 | `users.guest_data_decided` | #22 |
| 3 | `synced_at` v treh tabelah, tabela `sync_state` | #21 |
| 4 | Nastavitve uporabnika v `user_settings` | #8 |
| 5 | Rezultati kvizov v `quiz_results` | #12 |
| 6 | Tabela `materials` in indeks po predmetu | #51 |
| 7 | Dopolnitev manjkajoče tabele rezultatov v lokalnih prototipih v5 in v6 brez prepisovanja obstoječih podatkov | #51 |
| 8 | Prototip je dodal `file_key`. Nove namestitve ga dobijo že v koraku 6. | #51 |
| 9 | Pretvorba starih številskih ID-jev v UUID, ohranitev prilog in sprožilec za mehki izbris gradiv ob izbrisu predmeta | #51 |

Nova namestitev ustvari shemo 1 in izvede vse kasnejše korake. Obstoječa baza na napravi izvede le korake, ki jih še nima (`AppDatabase.migrations`), zato uporabnik ob posodobitvi aplikacije ne izgubi podatkov. Nadgradnjo iz različice 1 preverja test `baza različice 1 se nadgradi brez izgube podatkov`.

**Nova sprememba sheme:** povečaj `AppDatabase.version`, dodaj korake v `migrations`, napiši test nadgradnje in posodobi ta dokument.

## 7. Sinhronizacija s Firestore

### Struktura v oblaku
```
users/{uid}/subjects/{id}
users/{uid}/tasks/{id}
users/{uid}/sessions/{id}
```
Polja dokumenta so enaka stolpcem v SQLite (brez `synced_at`), dodano je `server_updated`: čas, ki ga postavi strežnik (`FieldValue.serverTimestamp()`).

### Potek ene sinhronizacije (`SyncService.sync`)
1. **Prenos s strežnika:** dokumenti z `server_updated` večjim od `sync_state.last_pulled`. Uporabljamo strežniški čas, ker se ure naprav lahko razlikujejo.
2. **Reševanje sporov:** če je vrstica lokalno spremenjena in ima novejši `updated_at`, ostane lokalna različica; sicer velja prenesena. Vse prenesene vrstice se zapišejo v eni transakciji.
3. **Pošiljanje:** vse vrstice, pri katerih `synced_at` ni enak `updated_at`. Po uspešnem pošiljanju dobi vrstica `synced_at = updated_at`, a le, če se medtem ni ponovno spremenila.

Najprej prenašamo, nato pošiljamo, da ne prepišemo novejše spremembe z druge naprave.

Posebnosti:
- Posodobitev ne uporablja `INSERT OR REPLACE`: ta vrstico najprej izbriše, tuji ključi pa bi s predmetom izbrisali tudi njegove naloge in seje.
- Če na dveh napravah brez povezave nastane predmet z istim imenom, prenesen dobi številko (»Fizika (2)«), da se nobeden ne izgubi.

### Povezava in napake
- Sinhronizacija se sproži ob prijavi, ob obnovitvi povezave (`connectivity_plus`), ob vrnitvi v aplikacijo, vsako minuto in z gumbom »Sinhroniziraj zdaj«.
- Brez povezave aplikacija deluje z lokalno bazo. Spremembe ostanejo označene in se pošljejo ob naslednji uspešni sinhronizaciji.
- Firestore nima lastnega predpomnilnika (podatke hrani SQLite). Zahteva brez odgovora v 20 sekundah šteje kot izpad povezave.
- Plošča računa pokaže stanje (*Sinhroniziram*, *Brez povezave*, *Napaka sinhronizacije*), število čakajočih sprememb in čas zadnje sinhronizacije. Ob težavi ima ikona računa rdečo oznako.

### Varnostna pravila
Pravila so v [`firestore.rules`](../firestore.rules):
- prijavljeni uporabnik bere in piše **samo** dokumente pod `users/{svoj uid}`,
- zapis mora imeti isti `id` kot dokument, strežniški čas in `deleted` 0 ali 1,
- brisanje dokumentov ni dovoljeno (izbris je zapis z `deleted = 1`),
- vse ostalo je zavrnjeno.

Objava: `firebase deploy --only firestore:rules`.

## 8. Vodič: pogled v bazo na simulatorju iOS

1. Zaženi aplikacijo na simulatorju in dodaj predmet.
2. Poišči datoteko baze:
   ```sh
   find ~/Library/Developer/CoreSimulator/Devices -name studyflow.db
   ```
3. Odpri jo z `sqlite3 <pot>` in preveri:
   ```sql
   PRAGMA user_version;                         -- različica sheme (9)
   SELECT name, synced_at = updated_at FROM subjects WHERE deleted = 0;
   SELECT * FROM sync_state;
   ```
4. Pri prijavljenem uporabniku je isti predmet v Firebase konzoli pod *Firestore Database → users → {uid} → subjects*.

## 9. Testi

| Datoteka | Kaj preverja |
|---|---|
| `test/models_test.dart` | Pretvorbo modelov in validacijo |
| `test/database_test.dart` | Shemo, omejitve, transakcije in repozitorije z bazo v pomnilniku |
| `test/user_repository_test.dart` | Prenos podatkov gosta, ločene račune, nadgradnjo baze |
| `test/sync_service_test.dart` | Sinhronizacijo z dvema napravama in lažnim Firestore |
| `test/sync_controller_test.dart` | Stanja sinhronizacije in ponovni poskus ob obnovitvi povezave |
