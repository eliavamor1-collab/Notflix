# 🎬 תיקיית התוכן

כל מה שהאפליקציה מציגה מגיע מכאן.

## 📁 מבנה

```
content/
├── thumbnails/     ← תמונות הכותרים
└── videos.json     ← רשימת הסרטונים
```

## 🖼️ הוספת תמונה

כל התמונות בקטלוג מוזרמות מהאינטרנט דרך `thumbnailUrl`. אם הקישור לא נטען, מוצגת
תחליף גרפי עם האות הראשונה של השם — לא תלוי באף קובץ מקומי.

## 📝 הוספת סרטון

הוסף אובייקט ל-`videos.json`:

```json
{
  "id": "4",
  "title": "שם הסרט",
  "driveLink": "https://drive.google.com/file/d/FILE_ID/view",
  "thumbnailUrl": "https://example.com/poster.jpg",
  "description": "תיאור",
  "duration": "2:15:00",
  "category": "פעולה",
  "year": 2024,
  "featured": false
}
```

### שדות

| שדה | חובה | תיאור |
| --- | --- | --- |
| `id` | ✅ | מזהה ייחודי |
| `title` | ✅ | שם הכותר |
| `driveLink` | ✅ | קישור Google Drive (מומלץ) או קישור gdplayer |
| `thumbnailUrl` | ❌ | פוסטר (2:3) מ־`media.themoviedb.org/t/p/w500/` |
| `backdropUrl` | ❌ | רקע רחב (16:9) מ־`/t/p/w780/` — לבילבורד ולדף הפרטים |
| `description` | ❌ | תיאור קצר |
| `duration` | ❌ | `2:15:00` |
| `category` | ❌ | קטגוריה לתצוגה בשורות |
| `year` | ❌ | שנה |
| `featured` | ❌ | הצג בבילבורד הראשי |

> `videos.json` נארז כ-asset. אחרי עריכה יש להריץ מחדש את האפליקציה.
> "נקה מטמון תמונות" בתפריט הפרופיל משחרר את זיכרון התמונות וטוען אותן מחדש.

## 🔗 קישור Drive

1. העלה את הסרטון ל-Google Drive.
2. לחץ ימני → Share → "Anyone with the link".
3. העתק את הקישור והדבק ב-`driveLink`.

בזמן הצפייה האפליקציה מייצרת קישור embed טרי דרך gdplayer.to — אין צורך להעתיק קישור
מ-gdplayer ידנית. קישור `gdplayer.to/embed/...` קיים עדיין יעבוד כפי שהוא.
