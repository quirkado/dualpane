# Commander 1.5: mätt mot den levererade 1.4

Samma Mac mini (arm64), macOS 27.2.1, lokala Mr_Jones. Ingen nätverksdisk.
Testlast: 19 800 filer och 200 mappar. Alla filåtgärder hade källa och mål i
projektets testkataloger, bortsett från själva flytten av testobjekt till macOS papperskorg.

## Användarens signerade `.app`

Median av **tre separata starter per version**, varm filcache. Samma bundle-ID,
certifikat, fönsterstorlek och datamängd. Tider från `open`; söktiden inkluderar
inmatning och väntan på rätt träffantal i macOS tillgänglighetsträd.

| Mätning | 1.4 | 1.5 |
|---|---:|---:|
| Fönster åtkomligt | 228 ms | 217 ms |
| Alla 20 000 rader klara | 279 ms | 277 ms |
| Fysiskt minnesavtryck efter 250 ms med färdig lista (`ri_phys_footprint`) | 65,91 MiB | 53,47 MiB |
| `fil 019` inmatat → 100 av 20 000 träffar | 112 ms | 99 ms |
| Exakt filstorlek, signerad körbar Mach-O | 441 968 byte | 275 184 byte |
| Produktionskod, `wc -l Sources/*.swift` | 1 297 | 1 277 |

Listklar från `open`, samtliga prov: **307 / 267 / 279 ms** respektive
**351 / 266 / 277 ms**. Det visar ingen tydlig startvinst. Minnesvärden:
64,94 / 66,00 / 65,91 respektive 53,36 / 53,47 / 53,58 MiB. Detta är
**processens fysiska avtryck**, inte summan av virtuell minnesreservation.

## Alla mätpunkter i AppKit-/fillogikprovet

`main.swift` länkas till verklig appkod (alla `Sources` utom startfilen).
Tre nya processer per version kördes växelvis, fem arbetscykler per process.
Tabellen visar medianen av tre processmedianer. Uppstart och minnestillstånd
samplas en gång per process. Dessa siffror är från testhärningen, inte mått på
hela den signerade appen. Endast aktuellt arbete tidtas; exempelvis är tiden för
rullning geometri/visning av begärd position, inte ett mått på bildfrekvens.

| Moment | 1.4 ms | 1.5 ms |
|---|---:|---:|
| Skapa fönster och paneler | 32,451 | 35,021 |
| Första stora lista klar efter konstruktion | 87,953 | 87,486 |
| Filtrera till 100 rader | 62,054 | 45,031 |
| Rensa filtret till alla rader | 48,488 | 6,915 |
| Tre täta sökändringar, rätt sista resultat och rensning | 107,893 | 51,845 |
| 20k: namn, stigande / fallande | 0,108 / 2,464 | <0,001 / 2,480 |
| 20k: storlek, stigande / fallande | 2,344 / 2,203 | 2,352 / 2,341 |
| 20k: datum, stigande / fallande | 0,888 / 1,002 | 0,907 / 1,044 |
| Rubriksortering i liten panel: namn / storlek / datum | 0,015 / 0,147 / 0,020 | 0,014 / 0,122 / 0,019 |
| Byt till kompakt lista / rutnät / detaljer | 8,067 / 4,588 / 17,697 | 4,814 / 4,537 / 16,184 |
| Rulla lista till rad 19 900 och tillbaka | 3,387 | 3,304 |
| Rulla rutnät till objekt 19 900 | 0,116 | 0,111 |
| Markera alla 20k rader | 0,409 | 0,415 |
| Validera alla menykommandon 50 gånger | 0,089 | 0,061 |
| Quick Look: fråga efter antal + 100 objekt ur 20k markerade | 60,621 | 1,087 |
| Quick Look: öppna/stäng i AppKit | 1,203 | 1,237 |
| Växla panel två gånger | 0,037 | 0,036 |
| Ändra/återställ fönsterstorleken med två jämnbreda paneler | 4,492 | 4,339 |
| Lägg till favorit, öppna från motpanelen, ta bort | 13,028 | 9,969 |
| Historik bakåt till stor katalog / framåt till liten | 107,006 / 9,021 | 112,583 / 5,569 |
| Skapa mapp / byt namn / flytta fil | 0,081 / 0,094 / 0,054 | 0,077 / 0,097 / 0,053 |
| Kopiera mapp med 1 MiB, byteinnehåll kontrollerat | 0,268 | 0,264 |
| Namnkrock: hoppa över / nytt namn / avbryt | 0,030 / 0,203 / 0,021 | 0,030 / 0,199 / 0,021 |
| Stoppa självflytt / flytta till papperskorgen | 0,016 / 0,376 | 0,016 / 0,376 |

Fysiskt avtryck i härningen (MiB): tom process **5,95 → 5,92**; färdig 20k-lista
**49,24 → 36,81**; efter första vycykeln **69,53 → 57,80**; efter fem fulla
arbetscykler **88,16 → 80,64**. Inkluderar AppKit, Quick Look och systemcachar.
Detta är inget långtidstest för minnesläckor.

## Verkliga användarflöden på skrivbordet

`../desktop.py` och `../../mouse-probe.swift`: en verifierad körning per version.
Tiderna **inkluderar** fokusbyte, syntetiska mushändelser, eventuella bekräftelser,
åtkomst till tillgänglighetsträdet och kontroll av resultat på disk. De är
funktionsprov med tidsgräns, inte isolerade hastighetsmätningar av filsystemet.

| Flöde | 1.4 ms | 1.5 ms |
|---|---:|---:|
| Mellanslag → rätt text i Quick Look / stäng | 447 / 493 | 416 / 500 |
| Dra mapp med undermapp, lista → rutnät | 1 530 | 1 497 |
| ⌘-dra fil åt andra hållet | 1 673 | 1 673 |
| F2 namnbyte / F7 ny mapp | 818 / 884 | 794 / 844 |
| ⌘⌫ på två markerade objekt | 291 | 278 |
| Dubbelklick / ⌘↑ | 497 / 322 | 488 / 335 |
| Öppna/avbryt macOS mappväljare | 1 218 / 624 | 1 602 / 640 |

I slutversionen passerade också **38/38** fil- och regressionskontroller:
tidigare 34, plus en oberoende jämförelse mot Foundations katalog-API (metadata,
länkar, paket, dolda objekt, sortering, filtrering och läsfel).

## Vad som ändrades

- Läs katalogen med förhämtade metadata i batchar om 256. En rad behåller
  delad föräldramapp, namn, typ, storlek och datum; en full fil-URL skapas först
  när den behövs. Katalogläsfel rapporteras även av den strömmade läsaren.
- Återanvänd namnsorteringen och högst en alternativ sortering. Vid rensning
  utan omsortering behövs ingen väntande sökuppgift. Senaste generationen
  vinner och slutförda jobb släpper sina snapshots.
- Skapa rutnätet först när det används. Listlägena delar samma tabell och kan
  växla kolumner utan omladdning. Quick Look återanvänder aktuell markering
  och accepterar `NSURL` direkt. Överföringar behåller räknare i stället för
  att hålla kvar alla redan behandlade URL:er.
- Helmoduloptimering och länkarens `-x` och `-dead_strip` före signering.
  Test av `-Osize` gav inte mindre binär än `-O`; en egen rutnätslayout gav
  ingen tydlig vinst över AppKit som motiverade mer produktionskod.

## Reproduktion

Råutdata finns lokalt i `build/pass15/`: `live14.log`, `live15.log`,
`bench-v{14,15}-{1,2,3}.log` och `desktop{14,15}.log`.
Källbaslinjen ligger i `build/pass15/before/`. Exempel från projektroten (zsh):

```zsh
src=(Sources/*.swift); src=(${src:#*/main.swift})
swiftc -O -whole-module-optimization -Xlinker -dead_strip -Xlinker -x \
    "${src[@]}" tests/performance/pass15/main.swift -o build/pass15/runner15
build/pass15/runner15
```

För den signerade appens mätning används `../ui.swift` med `COMMANDER_SIGNED_TEST=1`
och det ordinarie bundle-ID:t. Den tidigare versionens härning kompileras med
`-O` utan helmoduloptimering, samma källista från `build/pass15/before`.
Tillgänglighetsåtkomst krävs för skrivbordsproven. Använd projektets testmappar.
