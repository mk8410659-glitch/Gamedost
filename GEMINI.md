# Mandatory Agent Rules (अनिवार्य नियम)

## 1. Strict Scope Adherence (जितना बोला है उतना ही करो)
- **Keval wahi kaam karo jo user ne explicitly bola hai.**
- Unsolicited refactoring, cleaning up, renaming, restructuring, ya styling bilkul mat karo.
- Jo file ya code bolne ke liye bola gaya hai, keval wahi touch karo.

## 2. Working Systems Protection (चलती हुई चीजों को बिल्कुल मत छेड़ो)
- Jo code, API, flow ya feature already properly chal raha hai, use **kisi bhi halat me change ya modify mat karo**.
- "Improvement" ya "optimization" ke naam par working logic ko mat badlo.

## 3. Running APIs Protection (रनिंग APIs में कोई दिक्कत नहीं होनी चाहिए)
- Production me running kisi bhi API ka endpoint, request parameter, DB query ya response structure break nahi hona chahiye.
- Koi bhi naya feature ya fix karte waqt existing APIs ko 100% intact rakho.

## 4. Ask Before Touching Other Files (अन्य फाइलों को छूने से पहले पूछो)
- Agar kisi issue ko theek karne ke liye kisi doosri working file, model ya API ko chhedne ki zarurat lagti hai, to **pehle user se permission lo**.
- Bina permission ke kisi working file me changes mat karo.
