# PowerGrid – מודל סימולציה של רשת החשמל בישראל (MATLAB / Simulink / Simscape)

ארגז כלים ב-MATLAB לבנייה, סימולציה ואופטימיזציה של רשת ההולכה בישראל (400/161 ק"ו):
זרימת עומסים (DC ו-AC), שיבוץ אופטימלי שעתי (OPF) עם אגירה, השוואת טכנולוגיות הולכה,
מיקום ותכנון של מתקני אגירה, ויצוא אוטומטי למודל **Simulink / Simscape Electrical** ול-**MATPOWER**.

> ⚠️ **המודל מקורב ומיועד ללימוד ולמחקר.** הוא נבנה ממידע ציבורי (הספקים מקורבים של תחנות כוח,
> חלוקת ביקוש לפי אוכלוסייה, ותוואי הולכה סכמטיים). זה **אינו** המודל הרשמי של נגה / חח"י.
> יש לכייל את הנתונים (`data/israel_grid.m`) לפני שימוש לצורכי הנדסה.

## דרישות

| רכיב | נדרש עבור |
|---|---|
| MATLAB R2019b ומעלה | הכול |
| Optimization Toolbox (`linprog`) | OPF, אגירה, השוואת מסדרונות |
| Simulink + Simscape Electrical (Specialized Power Systems) | יצירת מודל Simscape (`build_simscape_model`) |
| MATPOWER (אופציונלי, חינמי) | הרצת `runpf`/`runopf` על הקובץ המיוצא |

הקוד רץ גם ב-**GNU Octave** (עם `glpk` במקום `linprog`) – חוץ מחלק ה-Simscape.

## התחלה מהירה

```matlab
>> cd PowerGrid
>> setup_powergrid          % מוסיף את התיקיות ל-path
>> main_demo                % הדגמה מלאה, סעיף אחר סעיף
>> run_tests                % בדיקות
```

## מבנה

```
PowerGrid/
├── setup_powergrid.m          הוספה ל-path
├── main_demo.m                סקריפט הדגמה (9 סעיפים)
├── data/israel_grid.m         נתוני הרשת: 40 צמתים, 61 ענפים, תחנות כוח, ביקושים, אגירה
├── lib/                       מנוע הסימולציה
│   ├── new_network / net_add / net_set / net_remove   עריכת הרשת
│   ├── dc_powerflow / ac_powerflow / ac_check          זרימת עומסים
│   ├── run_opf / annual_opf                            שיבוץ אופטימלי רב-שעתי
│   ├── tech_catalog / compare_corridor                 השוואת טכנולוגיות הולכה
│   ├── add_corridor / evaluate_corridor_options        הוספת קו וניתוח תועלת מערכתית
│   ├── rank_storage_sites / optimize_storage           מיקום ותכנון אגירה
│   ├── plot_grid / plot_dispatch                       גרפים
│   └── export_matpower                                 יצוא ל-MATPOWER
├── simscape/build_simscape_model.m   מחולל מודל Simulink/Simscape אוטומטי
├── tests/run_tests.m
└── results/                   פלטים (קבצי MATPOWER, ‎.slx, ‎.mat)
```

## המודל

**תרחישים:** `israel_grid('2025')` – פחם באורות רבין ורוטנברג, כ-6.5 GW סולארי, שיא כ-17 GW.
`israel_grid('2030')` – יציאת הפחם (הסבה לגז + מחזורים משולבים חדשים), כ-15 GW סולארי,
2.5 GW / 10 GWh סוללות, שיא כ-20 GW. כל פרמטר ניתן לשינוי:

```matlab
net = israel_grid('2030', 'solar_mw', 20000, 'peak_mw', 21000, 'batteries', false);
```

**רשת:** שדרת 400 ק"ו (חדרה–חגית–אלון תבור–כסם–גזר–אשדוד–רוטנברג–צפית–רמת חובב)
ורשת 161 ק"ו אזורית (חיפה, גליל, גולן, תל אביב, ירושלים, באר שבע, ערבה, אילת ועוד).
כל מסדרון 161 ק"ו מייצג את המעגלים המקבילים באזור, ומספר המעגלים כויל כך שמערכת 2025 עומדת בשיא.

**תחנות כוח:** אורות רבין, רוטנברג, אשכול, רדינג, חיפה, חגית, גזר, אלון תבור, רמת חובב, צפית,
דוראד, דליה, OPC (רותם, חדרה, כסם, צומת), קוגנרציה, אגירה שאובה (גלבוע, כוכב הירדן),
סולארי מבוזר ב-20 צמתים ורוח בגולן.

## מה אפשר לעשות

### 1. שיבוץ אופטימלי (OPF) רב-שעתי
```matlab
R = run_opf(net, 'seasons', {'summer','winter','spring'}, 'co2_price', 50, 'line_margin', 0.9);
R.day(1).pg        % ייצור לכל יחידה, 24 שעות
R.day(1).loading   % עומס יחסי על כל קו
R.day(1).lmp       % מחירי צומת ($/MWh)
R.day(1).soc       % מצב טעינה של האגירה
plot_dispatch(R, 1); plot_grid(net, R, 1, 20);
ac_check(R, 1, 20) % אימות שעה בזרימת עומסים AC מלאה (מתחים, הפסדים)
```
האופטימיזציה ממזערת עלות ייצור (+מחיר פחמן +עלות אי-אספקה) בכפוף לזרימת DC, מגבלות קווים,
מגבלות יחידות, קצב שינוי בפחם, זמינות סולארית/רוח (כולל קיטום), אגירה וקווי HVDC.
`line_margin` < 1 מדמה עתודה לאבטחת N-1.

### 2. בחירת צורת ההולכה האידיאלית
```matlab
compare_corridor(1500, 120)                          % 1.5 GW ל-120 ק"מ
compare_corridor(800, 25, 'allow_overhead', false)   % אזור עירוני – רק כבלים
evaluate_corridor_options(net, 'ASHALIM', 'GEZ161')  % תועלת מערכתית מול עלות
```
השוואה בין קו עילי 161/400 ק"ו, כבל תת-קרקעי 161/400 ק"ו, ו-HVDC (עילי / כבל): מספר מעגלים
(כולל N-1), השקעה, הפסדים, תחזוקה, NPV, עלות מפולסת ‎$/MWh, השפעה נופית ורוחב רצועה.
`evaluate_corridor_options` מוסיף כל חלופה לרשת, מריץ OPF שנתי ומחשב את התועלת (חיסכון בעלויות,
פחות קיטום) מול העלות השנתית – ומדרג. הקטלוג (`tech_catalog.m`) פתוח לעריכה.

> הערה מעניינת: כבל AC בעל עכבה נמוכה שמוסף במקביל לרשת קיימת עלול **להחמיר** עומס
> (זרימה "מושכת" אל הכבל ומעמיסה קווים אחרים) – תופעה אמיתית שהמודל מראה.
> HVDC, לעומת זאת, נשלט ולכן לא סובל מכך.

### 3. אגירה – במרכז או בדרום?
```matlab
net = net_add(net, 'stor', 'name', 'BESS Tel Aviv', 'bus', 'TLV', 'p', 600, 'e', 2400);
rank_storage_sites(net, 500, 2000, {'TLV','PETAH','HOLON','ASHALIM','ARAVA'})
rank_storage_sites(net, 500, 2000, {'TLV','PETAH'}, 'line_margin', 0.8)   % רשת מתוחה
inv = optimize_storage(net, {'TLV','PETAH','ASHALIM','ARAVA'}, 'cost_mw_yr', 70e3)
```
`optimize_storage` הוא מודל השקעה: האופטימיזציה מחליטה **איפה וכמה** אגירה לבנות לפי עלות שנתית למגה-וואט.

תוצאות לדוגמה (תרחיש 2030): אגירה בדרום (ערבה / אשלים / רותם) מונעת קיטום סולארי של כ-400+ GWh בשנה;
אגירה במרכז (ת"א / פ"ת) כמעט חסרת ערך כשהרשת רחבה – אבל כשהרשת מתוחה (`line_margin 0.8`)
היא מונעת עשרות GWh של אי-אספקה בגוש דן.

### 4. עריכת הרשת
```matlab
net = add_corridor(net, 'HVDC Negev-Center', 'ASHALIM', 'KES161', 'hvdc_ohl');
net = add_corridor(net, 'New 161 cable', 'TLV', 'HOLON', 'cable161', 12, 2);
net = net_set(net, 'branch', 'ARAVA-EILAT', 'inservice', false);   % תקלה / N-1
net = net_set(net, 'gen', 'Eshkol', 'cost', 70);
net = net_add(net, 'gen', 'name', 'PV new', 'bus', 'ARAVA', 'pmax', 1000, ...
              'fuel', 'solar', 'cost', 0, 'co2', 0, 'profile', 'solar');
```

### 5. Simulink / Simscape Electrical
```matlab
build_simscape_model                 % ברירת מחדל: 2025, יום קיץ, שעת שיא 20:00
build_simscape_model('2030')         % תרחיש 2030
R = run_opf(net25);                  % או: רשת ושעה לבחירתך
mdl = build_simscape_model(net25, R, 1, 20, 'name', 'IsraelGrid2025_peak');
```
יוצר מודל Simulink תלת-פאזי (Phasor, ‏50 Hz) מבלוקי **Specialized Power Systems**:
כל קו ← `Three-Phase PI Section Line`, שנאי 400/161 ← `Three-Phase Transformer (Two Windings)`,
ביקוש ← `Three-Phase Series RLC Load`, תחנות ← `Three-Phase Source` (PV / Swing), סולארי, רוח, אגירה ו-HVDC ←
מקורות PQ, ומדידת מתח בכל צומת. הבלוקים ממוקמים לפי הקואורדינטות הגאוגרפיות, ואחר כך מורץ
Load Flow (`power_loadflow`) לאתחול. מכאן אפשר לדמות תקלות, ניתוק קווים, הוספת אגירה ועוד.

> המחולל מאתר את הבלוקים בספרייה לפי שם (נתיבי הספרייה השתנו בין גרסאות). אם שם פרמטר
> כלשהו שונה בגרסה שלך, תוצג אזהרה עם רשימת הפרמטרים שלא נקבעו – והמודל עדיין ייבנה.
> לא הייתה לי אפשרות להריץ MATLAB/Simulink בסביבה שבה המודל נכתב; שאר הקוד נבדק ב-Octave.

### 6. MATPOWER
```matlab
export_matpower(net, 'results/case_israel.m');          % ואז: runpf('case_israel')
export_matpower(net, 'results/case_h13.m', R, 3, 13);   % תמונת מצב של שעה מתוך OPF
```

## הנחות עיקריות ומגבלות
- פרמטרי קווים טיפוסיים: 400 ק"ו – ‏0.025+j0.31 Ω/km, ‏1,500 MVA למעגל; 161 ק"ו – ‏0.065+j0.40 Ω/km, ‏280 MVA.
- עלויות טכנולוגיה – אמות מידה בינלאומיות (USD 2024), עלויות דלק ופליטות מקורבות.
- פרופילים שעתיים מייצגים (קיץ / חורף / אביב) – ניתן להחליף בנתוני נגה ב-`get_profile.m`.
- OPF ליניארי (DC) ללא שיבוץ יחידות (unit commitment); אימות AC בנפרד ב-`ac_check`.
- מאגר רזרבה / יציבות דינמית אינם במודל ה-OPF (אפשר לבחון דינמיקה במודל ה-Simscape).
