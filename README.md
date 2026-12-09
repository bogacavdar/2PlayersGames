# İki Kişilik Oyunlar

Godot 4.4 ile yapılmış, aynı telefonda iki kişinin oynadığı oyunlar.

- Her oyun 2 kişi ya da 4 zorluk seviyeli bilgisayara karşı oynanır.
- **Bilardo** (8 top): istakayı geri çekerek vurma, vuruş noktası (falso), istaka eğimi (masse/pike), vuruş hizası kamerası, kayıt sistemi.
- **Hava Hokeyi**: aynı anda iki parmakla, 7 gole ilk ulaşan kazanır; bilgisayara karşı 4 zorluk.
- **Penaltı Atışı**: iki oyuncu (ya da oyuncu ve bilgisayar) yapay zeka kaleciye 5'er atış + seri penaltı; kaydırarak şut ve falso; kaleci 4 zorlukta.
- **Bowling**: 10 frame, strike/spare puanı; kaydırarak atış ve falso.
- **Tetris**: Cep Tetris'ten aktarıldı; 8 mod (Klasik, Ters Yerçekimi, Eriyen Bloklar, İki Kişi, Bomba, Karanlık, Bulmaca, Gizli Sıra) + bilgisayara karşı.
- **Basket Atışı**: her tur rastgele bir noktadan iki oyuncu da aynı yerden atar; 10 tur, çok basket atan kazanır.

Her `main` gönderiminde GitHub Actions oyunu test eder ve APK derler. APK `apk` dalına ve GitHub Pages'teki `indir/` sayfasına konur.
