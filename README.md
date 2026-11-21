# DualPane

Native macOS-filhanterare i Total Commander-stil: två oberoende, mus- och tangentbordsstyrda
filpaneler. Byggt med AppKit (Swift) och `swiftc` – inga externa beroenden, inget
Xcode-projekt.

## Kör

```sh
./build.sh          # bygger DualPane.app + build/run-tests
open DualPane.app
```

Appen är fäst i Dock på denna Mac. Ikonens original finns i `Assets/DualPane.svg`
och den färdiga flerstorleksikonen i `Assets/DualPane.icns`. Bygget bäddar in
ikonen före signering.

## Funktion

- Klicka på **stjärnan** för att spara den aktuella mappen som favorit. Klicka på
  en favorit för att öppna den i den panelen; högerklicka på favoriten för att ta
  bort genvägen. Favoriter delas mellan panelerna och sparas mellan starter.
- Över varje panel finns ikoner för **Ny mapp**, **Lista**, **Rutnät** och
  **Detaljerad lista**. Vyn sparas separat för varje panel. Detaljvyn kan sorteras
  genom att klicka på en rubrik.
- Klicka på en mapp i panelens brödsmulor för att gå direkt dit. Nedåtpilen
  vid sökvägen visar hela listan även när panelen är smal.
- **Sök** matchar fil- och mappnamn i aktuell mapp och dess undermappar, utan
  att indexera disken. Dolda objekt hoppas över som i fillistan, och symboliska
  länkar följs inte. Sökfältet och träffarna är separata i de två panelerna.
- **DualPane → About DualPane** visar appikonen, versionen och copyright.
- Dubbelklicka för att öppna. **Högerklick**, **⋯** eller appmenyn **Panel**
  har bland annat kopiering, flytt och förhandsvisning. ⌘- och Skift-klick flermarkerar.
- Dra filer och mappar till den andra panelen för att kopiera. Håll **⌘** under
  draget för att flytta. Släppet riktas till mappen som visas i målpanelen;
  bekräftelse och kollisionskontroll gäller även vid drag och släpp.
- **Tab** växlar panel; **pilar** navigerar; **Retur** öppnar. I listvyer växlar
  även ←/→ panel; i rutnätet flyttar de markeringen.
- **⌘↑** går till föräldermappen. **Skift–mellanslag** växlar markering och
  **Skift+↑/↓** utökar den.
- **Mellanslag** eller **F3** öppnar/stänger Quick Look; **F5** kopierar,
  **F6** flyttar och **F7** skapar en ny mapp.
- **F2** eller **Byt namn…** i snabbmenyn byter namn på markerad fil eller mapp.
  **⌘⌫** eller **Flytta till papperskorgen** i snabbmenyn tar bort markerade
  objekt från panelen utan permanent radering.
- Kopia/flytt visar källa, mål och antal objekt först. Namnkrock: **nytt namn**
  (standard), **hoppa över** eller **avbryt**. Skriver aldrig över.
- En mapp kan inte kopieras/flyttas in i sig själv (hela operationen stoppas).
- Slutförda och avbrutna filåtgärder ger ingen resultatruta. Appen visar en
  efterföljande ruta bara vid fel.
- Panelernas senast valda mappar sparas i `UserDefaults` och återställs vid nästa start.

## Bygg och test

- `Sources/` – appkällan. `FileOperations.swift` är ren fillogik (ingen AppKit) och
  delas av app och testhärning.
- `tests/main.swift` – 42 kontroller. Kör `./build/run-tests "$PWD/Testfiler/Automatiska"`;
  varje körning skapar en egen undermapp utan att skriva över tidigare prov.
- `tests/mouse-probe.swift` – hjälpverktyg för manuella musprov under `Testfiler/`.
  Använd `DUALPANE_SIGNED_TEST=1` för att testa den signerade appen i stället
  för att starta nya kopior med separata macOS-behörigheter.
- [Prestandapass 1.5 mot 1.4: minne, svarstider och funktionsprov](tests/performance/pass15/RESULTAT.md).
- [Tidigare prestandamätningar](tests/performance/README.md).
- `build.sh` – kompilerar med `swiftc` och sammanställer `.app`-bunden manuellt.
  När en godkänd lokal signeringsidentitet är konfigurerad i `build/signing-identity`
  eller `DUALPANE_SIGN_IDENTITY` bevaras appens kodidentitet mellan byggen. Det
  ändrar inga macOS-behörigheter och den första åtkomsten kan fortfarande kräva tillstånd.

Repo:t innehåller källkod, ikonresurser och testunderlaget i `Testfiler/Visning`.
Appbundeln, lokala signeringsinställningar, skärmdumpar och genererade testkörningar
versionshanteras inte. Historiska prestandaprov kan kräva lokala jämförelsebyggen.

## Status

Favoriter, tre vyer, Quick Look, filöverföring, namnbyte, papperskorg och ny
mapp har provats i körande app. Bundle-ID och inställningsnycklar är oförändrade
sedan namnbytet.
Arkivhantering, filsynk och massomdöpning ingår inte.
