# StudyFlow — izvor in dovoljenja za zvoke

**Datum priprave:** 14. december 2026
**Namen:** ambientalna zvočna podlaga v Pomodoro modulu.

## Izvor posameznih datotek

| Datoteka | Izvor / način nastanka | Zunanji posnetki ali vzorci |
|---|---|---|
| `assets/audio/rain.mp3` | Programsko sintetiziran šum padavin in kapljic; izvorna skripta `tools/generate_ambient_audio.py` | Ne |
| `assets/audio/nature.mp3` | Programsko sintetiziran veter/voda in ptičje žvižganje; ista skripta | Ne |
| `assets/audio/lofi.mp3` | Programsko sintetizirani akordi, bas in ritem; izviren vzorec not v skripti | Ne |
| `assets/audio/piano.ogg` | Programsko sintetizirana originalna klavirska melodija in spremljava; ista skripta | Ne |

Datoteke so bile **ustvarjene posebej za ta projekt s skripto**, brez
prenosa ali predelave tujih zvočnih posnetkov, sample packov, skladb
ali MIDI-datotek. Preverljivo poreklo je dokumentirano s priloženo
izvorno kodo; uporabljena so naključno generirana valovanja, filtri in
izvirne note.

Zvočni posnetek `piano.ogg` **ni Mozartova skladba ali posnetek** in ga
ne smemo tako predstavljati v aplikaciji.

## Uporaba in licenčni status

Za te štiri *novogenerirane* datoteke ni potrebna atribucija zunanjega
avtorja posnetka, ker noben zunanji posnetek ni bil uporabljen. Skripto
in zvoke je za študentski projekt StudyFlow ustvaril pomočnik AI po
navodilu ekipe. Če projekt javno objavimo, naj ekipa potrdi, pod katero
licenco objavlja svoja projektna sredstva; ne pripisujemo jim samodejno
pravnega statusa »public domain« ali licence CC0.

Oznaka licence za *kodo orodij*, kot so NumPy/SciPy/FFmpeg, ni licenca
za zvočni posnetek; orodja sama niso vključena v Android aplikacijo.

## Reprodukcija

Za ponovno generiranje se uporabljajo Python, NumPy, SciPy in FFmpeg.
Iz korena repozitorija izvedi:

```powershell
python tools/generate_ambient_audio.py
```

Skript ustvari štiri datoteke na navedenih poteh. Runtime aplikacija ne
potrebuje Pythona, FFmpeg ali SciPy; Flutter predvaja končne datoteke.

**Pomembno:** predhodne demo zvočne datoteke neznanega izvora se s temi
novimi posnetki zamenjajo. Če imaš v mapi tudi `piano.mp3`, ta ni
uporabljen v trenutni aplikaciji in naj se ne dodaja v Git.
