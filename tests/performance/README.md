# Commander 1.2 – prestandapass

Lokala prov på Mac mini, arm64, macOS 27.2.1. Samma mapp på Mr_Jones i båda
versionerna: 19 800 filer och 200 mappar under `Testfiler/Prestanda20k`.

| Mätning | Före | Efter |
| --- | ---: | ---: |
| Läsning och grundsortering, median av fem varma körningar | 119,0 ms | 95,6 ms |
| Samma åtta sökningar, median av fem varma körningar | 77,0 ms | 64,8 ms |
| Appfönstret åtkomligt från `open`, median av tre varma GUI-prov | 349 ms | 208 ms |
| Alla 20 000 objekt klara från `open`, samma GUI-prov | 357 ms | 273 ms |
| Snabb inmatning av `fil 019` till rätt 100 träffar, samma GUI-prov | 192 ms | 107 ms |

`main.swift` mäter den faktiska filladdaren från respektive version och jämför
radantalet för samma åtta sökningar. `ui.swift` startar ett separat lokalt
testbundle, mäter fönster och status via tillgänglighets-API:t och skickar riktiga
tangenthändelser. Första startparet med nya testbundle-ID:n ingår inte i de
varma medianerna: första efterkörningen tog 2267 ms till färdig lista; orsaken
isolerades inte. Värdena gäller denna maskin och testmapp, inte alla diskar.

Rutnätet i den signerade leveransen öppnades också med 20 000 objekt.
En riktig mushjulshändelse ändrade synliga brickor från bland annat `Mapp 0055`
till `Mapp 0125` (kontrollerat i skärmbilder med OCR).

## Återupprepa modellmätningen

Från projektroten, med den tidigare modellkällan i `build/baseline/FileModel.swift`:

```sh
swiftc -O -D BASELINE build/baseline/FileModel.swift tests/performance/main.swift -o build/perf-before
swiftc -O Sources/FileModel.swift tests/performance/main.swift -o build/perf-after
build/perf-before "$PWD/Testfiler/Prestanda20k"
build/perf-after "$PWD/Testfiler/Prestanda20k"
```

GUI-provet kräver tillgänglighetsåtkomst. Undvik att skapa nya testbundle-ID:n
under obevakade körningar: de kan utlösa macOS behörighetsfrågor.
