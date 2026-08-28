# Fonts

The Android build fetches **Geist** and **Geist Mono** from the Google Fonts provider at
runtime. iOS has no equivalent provider, so `ODFont` uses bundled faces when they are
present and otherwise falls back to the system faces with matching design (default for
text, monospaced for figures). The app looks correct either way.

To use the real faces:

1. Download Geist and Geist Mono (SIL Open Font License) and put the `.ttf` files in
   `OpenDash/Resources/Fonts/`. `ODFont` looks for the PostScript names `Geist` and
   `GeistMono-Regular`.
2. Add a `UIAppFonts` array to `Config/OpenDash-Info.plist` listing each file name, e.g.

   ```xml
   <key>UIAppFonts</key>
   <array>
       <string>Geist-Regular.ttf</string>
       <string>Geist-Medium.ttf</string>
       <string>Geist-SemiBold.ttf</string>
       <string>Geist-Bold.ttf</string>
       <string>GeistMono-Regular.ttf</string>
   </array>
   ```

Leave `UIAppFonts` out until the files are actually there — iOS logs a warning for every
declared font it cannot find.
