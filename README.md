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
├── main_demo.m                סקריפט הדגמה (10 סעיפים)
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
├── simscape/                  מודל רשת ב-Simscape Electrical
│   ├── build_simscape_model.m     בניית המודל (פרמטרים מ-GP)
│   ├── grid_params.m              מבנה הפרמטרים GP
│   ├── grid_model_set.m           שינוי פרמטר + Load Flow
│   ├── build_ee_grid_model.m      מודל Simscape Electrical (ee_lib) ל-R2026a ואילך
│   ├── ee_set.m / ee_connect.m    קביעת פרמטרים וחיבורים לפי תוויות
│   ├── ee_probe.m                 תיעוד שמות הבלוקים בגרסה המותקנת
│   ├── run_ee_grid.m              הרצה עם מדידת זמנים (tic/toc) לכל שלב
│   ├── ee_map_background.m        מפת ישראל מאחורי הבלוקים במודל
│   ├── plot_ee_map.m              המפה מובהרת (`'fade'`, ברירת מחדל 0.45) ורשת ההולכה מצוירת עליה בקווים עבים (400 kV אדום, 161 kV כחול);
הבלוקים מוגדלים (`'blockscale'`, ברירת מחדל 2) וצבועים לפי סוג. תוצאות הסימולציה על מפה עם סרגל זמן
│   ├── gp_powerflow.m             זרימת עומסים מקובץ הפרמטרים + אתחול מקורות
│   └── export_grid_mdl.m          יצוא המודל לקובץ ‎.mdl
├── models/                    מודלים מוכנים: IsraelGrid.mdl, IsraelGridFrequency.mdl + קבצי פרמטרים
├── simulink/                  מודל דינמיקת תדר (3 אזורים)
│   ├── build_frequency_model.m    בניית מודל Simulink עם חלון פרמטרים
│   ├── freq_params.m              חישוב פרמטרים מהרשת
│   ├── freq_sim.m                 אותו מודל כקוד (לבדיקה / בלי Simulink)
│   └── export_frequency_mdl.m     יצוא המודל לקובץ ‎.mdl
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

### 5. מודלים ב-Simulink / Simscape – עם פרמטרים לשינוי

#### 🖱️ ממשק גרפי – בחירת תחנות, pu / יחידות אמיתיות
> **קיצור דרך בשולחן העבודה (Windows)**: לחיצה כפולה על `tools\windows\install_shortcut.bat` יוצרת קיצור **PowerGrid**
> (אייקון כובע בוגרים כחול עם M.A. בצהוב) שפותח את MATLAB העדכני המותקן בתיקיית המאגר ומריץ `setup_powergrid; grid_gui`.
> גרסת MATLAB אחרת: `powershell -ExecutionPolicy Bypass -File tools\windows\create_shortcut.ps1 -Matlab "C:\...\bin\matlab.exe"`.

```matlab
setup_powergrid
grid_gui
```
- **טבלת התחנות**: סמנו `Include` לתחנות שמשתתפות (או לחצו על תחנה במפה). כפתורים: All, None, 400 kV, North/Center/South, Invert.
- **זרימת עומס** של הרשת הנבחרת מתעדכנת מיד (`gp_subset`): תחנות שנותקו מתחנת ה-swing מסומנות בכתום ומושמטות;
  אם תחנת ה-swing הוסרה – הגנרטור הגדול שנשאר מחליף אותה.
- **pu / Real**: עומס, ייצור, מתח, הפסדים ותחנת ה-swing ב-pu (בסיס 100 MVA) או ב-MW / kV. אותה בחירה קובעת את
  יחידות ה-Scope במודל (pu או kV) ואת התוויות במפת התוצאות.
- **Build model** → `build_ee_grid_model('buses', ..., 'units', ...)`; **Run** → `run_ee_grid` ואז `plot_ee_map`.
  המודל זוכר את הבחירה (ה-InitFcn מריץ את `gp_subset`), ושינויים ב-`models/IsraelGrid_params.m` עדיין נכנסים לתוקף.
- **עריכת עומסים וייצור (בלי לגעת בקוד)**: בלשונית *Substations* העמודות Load P, Load Q, Cap. (קבלים), Gen,
  Renew., Storage ו-Vset ניתנות לעריכה (ב-pu או ב-MW/MVAr לפי הבחירה), וגם Source (האם יש לתחנה מקור).
  בלשונית *Lines and transformers*: `In service` וזמן פתיחת המפסק (`1e6` = לא נפתח).
  כל שינוי פותר מחדש את זרימת העומס ו**נשמר מיד** ל-`models/grid_settings.json`, יחד עם בחירת התחנות ואפשרויות הסימולציה.
  `IsraelGrid_params` מחיל את הקובץ, כך שהמודל ב-Simscape משתמש באותם ערכים בהרצה הבאה, וה-GUI נפתח איתם בפעם הבאה.
  **Defaults** מוחק את הקובץ וחוזר לערכי `models/IsraelGrid_params.m`.
- **הוספת צרכן / מקור / אגירה**: בלשונית *Add element* בוחרים סוג (צרכן, מקור קונבנציונלי, מקור מתחדש, אגירה),
  לוחצים על המקום במפה – התחנה הקרובה נבחרת כנקודת חיבור ואורך הקו מחושב מהמרחק (אפשר לשנות) – קובעים שם, P ו-Q
  (או Vset למקור/אגירה; באגירה P חיובי = פריקה, שלילי = טעינה). יחידות ההזנה נבחרות ב-*Input units*: ערכים אמיתיים (MW, MVAr, kV) או pu ולוחצים **Add**. נוצר פס חדש עם קו באותו מתח לתחנה
  (פרמטרי הקו = החציון של קווי אותו מתח, `gp_add_element`), והוא נשמר בהגדרות ונבנה במודל Simscape ובמפה כמו כל פס.
  בטבלת האלמנטים שנוספו: **Remove selected** (מסיר גם אלמנטים שמחוברים אליו), **Show on map**, ועריכת אורך הקו.
- **הזזת אלמנט**: לוחצים על האלמנט במפה (או בוחרים שורה ולוחצים **Move on map**) ואז לוחצים על המקום החדש;
  לחיצה נוספת על האלמנט מבטלת. אפשר גם לערוך Lat / Lon בטבלה. אורך הקו (וקווים של אלמנטים שמחוברים אליו)
  מחושב מחדש מהמרחק, וזרימת העומס נפתרת מחדש. כדי לעדכן את מיקום הבלוקים ב-Simulink – **Build model**.
- **רשת החלוקה (מתח גבוה → מתח בינוני → מתח נמוך)** – לשונית *Distribution (MV / LV)*. לכל תחנת 161 kV עם צריכה
  אפשר לסמן `Take part`, ואז נוסף מתחתיה עץ חלוקה (`gp_distribution`):
  שנאי 161/22 kV (33 kV בדרום, יחידות של 75 MVA) → פס מתח בינוני → קווי הזנה (feeders) → **מרכזי חלוקה**
  (צרכני מתח בינוני – תעשייה ומסחר גדול – וסוללת קבלים) → שנאי חלוקה 22/0.4 kV (יחידות של 630 kVA) → **צרכני מתח נמוך**.
  הצריכה של התחנה עוברת למטה לעץ, כך שסך הצריכה נשאר זהה. הפרמטרים לכל תחנה: מתח MV, מספר מרכזי חלוקה, אורך קו הזנה,
  הספק של קו הזנה (קובע את מספר הקווים המקבילים), אחוז הצריכה במתח בינוני ואחוז הקבלים. בטבלה התחתונה רואים את
  רכיבי העץ של התחנה שנבחרה, עם המתח שלהם לפי זרימת העומס. **ברירת המחדל: רשת החלוקה לא משתתפת.**
  כל רכיב הוא שקול של רכיבים מקבילים רבים (למשל כל צרכני המתח הנמוך של מרכז חלוקה אחד בפס אחד) – לא כל שנאי ובית בנפרד.
- **ווסתי מתח (taps) בשנאים**: לכל שנאי יש יחס השנאה `tap` (1 = נומינלי; tap נמוך מ-1 מעלה את המתח בצד המשני).
  שנאי עם *מתח יעד* הוא ווסת תחת עומס (OLTC): זרימת העומס מזיזה את ה-tap בצעדים (`tap_step`, ברירת מחדל 1.25%) בתחום
  ±`tap_range` (10%) עד שהמתח בצד המשני בטווח של חצי צעד מהיעד. ה-Simscape משתמש באותו tap (מתח ראשוני = tap·kV).
  - לשונית *Lines and transformers*: `Auto tap`, `Tap [pu]` (ידני / ערך התחלה), `Target V`, תחום, צעד, ובתוצאה – ה-tap
    שנבחר בזרימת העומס ומיקומו בצעדים. שנאי ההולכה 400/161 נשארים כברירת מחדל ב-tap נומינלי (התוצאות לא השתנו).
  - רשת החלוקה: כברירת מחדל `Auto taps` – ווסת 161/22 kV מחזיק את פס המתח הבינוני ב-1.03 pu, ושנאי החלוקה
    (±5% בצעדים של 2.5%) מכוונים ל-1.00 pu במתח נמוך. המתח במתח נמוך יוצא בערך 0.99–1.00 pu (בלי taps: 0.93–0.97).
- **LV voltages** – גרף מתחי המתח הנמוך (0.4 kV) לאורך הסימולציה (`plot_lv_voltages(out)`): למעלה כל פס LV
  (צבע לכל תחנה, סגנון קו לכל מרכז חלוקה), עם תחום ±10% וערך זרימת העומס (עיגול בסוף); למטה המתח הנמוך ביותר /
  הממוצע / הגבוה ביותר. ה-GUI מודד תמיד את פסי ה-LV כשרשת החלוקה משתתפת, והגרף נפתח אוטומטית אחרי Run.
- **Close other windows** סוגר את כל חלונות הגרפים והתוצאות (ומסתיר את חלונות Simulink, בלי לסגור את המודלים) – חלון ה-GUI נשאר.
- שינוי עומס/ייצור דורש רק **Run**. שינוי בבחירת תחנות, Source, קו בשירות או מפסק משנה את מבנה המודל –
  השורה האדומה מבקשת **Build model**.

#### ‼️ MATLAB R2026a ואילך: מודל הרשת ב-Simscape Electrical (`ee_lib`)
ב-R2026a הוסרה הספרייה **Specialized Power Systems** (powerlib), ולכן `models/IsraelGrid.mdl` לא נפתח בגרסאות האלה
("The Specialized Power Systems library has been removed in R2026a"). לגרסאות האלה יש בונה מודל
מבלוקי Simscape Electrical העדכניים:
```matlab
setup_powergrid
build_ee_grid_model                  % בונה ושומר models/IsraelGridSimscape.slx
out = run_ee_grid;                   % מריץ ומודד זמנים (tic/toc) – results/ee_timing.txt
```
`run_ee_grid` מדפיס זמן לכל שלב: בנייה, הידור (update diagram – יצירת המשוואות של Simscape), אתחול
(מצב יציב) והרצה. אפשרויות: `run_ee_grid('stop',0.2,'timeout',600)`,
`run_ee_grid('rebuild',true,'breakers','none','formulation','time')`.
**על מפה:** הבלוקים ממוקמים לפי הקואורדינטות של התחנות (היטל Mercator), ומאחוריהם נוספת מפת ישראל
(`ee_map_background`, ברירת מחדל כשהמודל נפתח; `'basemap','satellite'`/`'topographic'`; ללא אינטרנט – `'landcover'`).
תוצאות הסימולציה על מפה עם סרגל זמן וכפתור Play: `plot_ee_map(out)`. למדידת מתח בכל הצמתים:
`build_ee_grid_model('measure','all')`.

הלוג נכתב ל-`results/ee_timing.txt` **לפני** כל שלב (כולל שימוש בזיכרון ב-Windows), כך שאם MATLAB קורס
השורה האחרונה מראה איפה. מבחן גודל: `run_ee_grid('ladder',[5 10 20 40])` – בונה ומריץ רשתות חלקיות
של 5/10/20/40 צמתים סביב חדרה ומודד זמן וזיכרון לכל אחת.
- קווים: `Transmission Line (Three-Phase)` (פרמטרים של רצף חיובי/אפס), מפסק `Circuit Breaker (Three-Phase)` רק בקווים
  שיש להם `trip_s` < 1e5 (ברירת המחדל `'breakers','trip'`; גם `'400'`, `'all'`, `'none'`) – כדי לנתק קו, קבעו לו
  `trip_s` ובנו מחדש; שנאים: `Two-Winding Transformer (Three-Phase)`; עומסים וקבלים: `Wye-Connected Load`;
  ייצור: `Voltage Source (Three-Phase)` מאחורי עכבת קצר; מדידת מתח (pu) בצמתים נבחרים עם Scope.
- Solver Configuration במצב **Frequency and time** (מהיר כמו phasor). ברירת המחדל מתחילה מאפס (מעבר התחלתי
  של עשרות ms), כי פתרון המצב היציב (`'steadystate',true`) לא התכנס ברשתות גדולות ב-R2026a.
- **אותו קובץ פרמטרים** – `models/IsraelGrid_params.m`: עורכים את הטבלאות ולוחצים Run.
- לשעה/תרחיש אחר: `build_ee_grid_model(net, R, d, hour)`.

הבונה קובע כל פרמטר לפי התווית שלו בחלון הבלוק ומחבר יציאות לפי התוויות שלהן, כדי להתאים להבדלי שמות בין גרסאות.
אם משהו לא נקבע, הוא ממשיך ורושם זאת ב-`results/ee_build_report.txt`. במקרה כזה הריצו `ee_probe` ושלחו את
`results/ee_probe.txt` – הקובץ מתעד את שמות הפרמטרים והיציאות המדויקים בגרסה שלכם.
> נבדק ב-R2026a Update 3: נבנה ללא אזהרות. מודל התדר (`IsraelGridFrequency`) אינו תלוי בספרייה שהוסרה.

#### מודלים מוכנים בתיקייה `models/` (פותחים ישירות)

| קובץ | מה זה | דרישות |
|---|---|---|
| `models/IsraelGrid.mdl` | רשת ההולכה המלאה ב-**Specialized Power Systems** (40 צמתים, 61 ענפים, 224 בלוקים) – **עד R2025b בלבד** | Simulink + Simscape Electrical |
| `models/IsraelGrid_params.m` | **כל הפרמטרים** של המודל בשתי טבלאות קריאות (צמתים, ענפים) | |
| `models/IsraelGridFrequency.mdl` | דינמיקת תדר, 3 אזורים, ב-**Simulink** (86 בלוקים) | Simulink בלבד |
| `models/IsraelGridFrequency_params.m` | הפרמטרים של מודל התדר | |

```matlab
setup_powergrid                    % מוסיף גם את models/ ל-path
open_system('IsraelGrid')          % או לחיצה כפולה על הקובץ
sim('IsraelGrid')
open_system('IsraelGridFrequency'); sim('IsraelGridFrequency')
```

**שינוי פרמטרים:** פותחים את קובץ ה-`_params.m`, משנים ערך בטבלה ולוחצים Run במודל.
המודל מריץ את קובץ הפרמטרים בכל הרצה (InitFcn). במודל הרשת הקובץ גם פותר מחדש את זרימת העומסים
ומעדכן את המתחים והזוויות של המקורות, כך שהסימולציה מתחילה בנקודת העבודה החדשה. דוגמאות בטבלאות:
`Pstor_MW` של `'TLV'` = 500 (סוללה בת"א), `trip_s` של `'TZF400-RHV400'` = 0.3 (ניתוק קו), `Pload_MW`, `len_km`, `shunt_MVAr`...
מתח כל צומת זמין כאות בשם `V_<bus>` (בלוק From בשם `V_TLV`, למשל).

המודלים שמורים בפורמט הטקסט של Simulink (`.mdl`) כדי שיהיה אפשר לעקוב אחרי שינויים ב-Git; אפשר לשמור אותם כ-`.slx` (Save As).
ליצירה מחדש עבור תרחיש או שעה אחרים:
```matlab
net = israel_grid('2030'); R = run_opf(net, 'seasons', {'spring'});
export_grid_mdl(net, R, 1, 13)                 % models/IsraelGrid.mdl  (צהרי אביב 2030)
export_frequency_mdl(freq_params(net, R, 1, 13))
```

**בדיקות שבוצעו (בלי MATLAB):** מודל התדר נקרא מקובץ ה-`.mdl` ונסומלץ בכלי עצמאי – התוצאה זהה ל-`freq_sim`
(שפל 49.7243 Hz). במודל הרשת, המעגל שוחזר מהחיבורים ומהפרמטרים בקובץ ה-`.mdl` ונפתר – המתחים
זהים לזרימת העומסים עד ‎7·10⁻⁶ pu. מה שלא נבדק: פתיחה בפועל ב-Simulink (שמות הפרמטרים של בלוקי
Specialized Power Systems ונתיבי הספרייה `powerlib/...`). אם מופיעה שגיאה בפתיחה – שלחו אותה ואתקן.

#### בנייה מתוך סקריפט (חלופה)
אותם מודלים אפשר לבנות גם ישירות דרך ה-API של Simulink:
##### א. מודל רשת מלא ב-Simscape Electrical – `build_simscape_model`
```matlab
build_simscape_model                 % 2025, יום קיץ, שעת שיא 20:00
build_simscape_model('2030')         % תרחיש 2030
mdl = build_simscape_model(net, R, 1, 20, 'name', 'IsraelGrid');   % שעה/רשת לבחירתך
```
מודל תלת-פאזי (Phasor, ‏50 Hz) מבלוקי **Specialized Power Systems**, כל 40 הצמתים ו-61 הענפים, ממוקמים לפי המפה:
קווים (`PI Section Line`) עם **מפסק** (`Three-Phase Breaker`) בכל קו, שנאי 400/161, עומסים וסוללות קבלים,
תחנות כוח (`Three-Phase Source`, PV / Swing), סולארי/רוח/HVDC (`RES_<bus>`, מקור PQ), אגירה (`STOR_<bus>`, מקור PQ),
ומדידת מתח ב-pu בכל צומת (`V_<bus>`).

**שינוי פרמטרים:** כל ערך בבלוקים הוא ביטוי של המבנה `GP` שנשמר ב-**Model Workspace** של המודל
(למשל העומס בתל אביב הוא `GP.Pload_MW(20)*1e6`). לכן משנים פרמטר בלי לבנות את המודל מחדש:
```matlab
grid_model_set('IsraelGrid', 'Pload_MW', 'TLV', 2200)        % ביקוש בתל אביב [MW]
grid_model_set('IsraelGrid', 'Pstor_MW', 'TLV', 500)         % אגירה בת"א פורקת 500 MW (שלילי = טעינה)
grid_model_set('IsraelGrid', 'Pgen_MW', 'HAD400', 2000)      % שיבוץ תחנה
grid_model_set('IsraelGrid', 'len_km', 'ARAVA-EILAT', 150)   % אורך קו
grid_model_set('IsraelGrid', 'trip_s', 'TZF400-RHV400', 0.3) % ניתוק קו 400 ק"ו ב-t=0.3s
grid_model_set('IsraelGrid', 'shunt_MVAr', 'JERUSALEM', 300) % סוללת קבלים
sim('IsraelGrid')
```
`grid_model_set` מעדכן את `GP` ומריץ מחדש את ה-Load Flow. אפשר גם לערוך את `GP` ידנית ב-Model Explorer
(‏Ctrl+H ← המודל ← Model Workspace). רשימת השדות: `help grid_params`.

##### ב. מודל דינמיקת תדר ב-Simulink – `build_frequency_model`
```matlab
build_frequency_model                % פרמטרים מחושבים מהרשת: 2025, שעת שיא
FP = freq_params(net30, R30, 3, 13); % או: 2030, צהרי אביב (אינרציה נמוכה)
build_frequency_model(FP)
```
מודל אזורי (צפון / מרכז / דרום) מבלוקי Simulink בסיסיים בלבד (לא צריך Simscape): משוואת התנופה
(אינרציה ושיכוך עומס), ווסת + טורבינה עם מגבלת רזרבה מסתובבת, תגובת תדר מהירה של סוללות,
AGC וקווי חיבור בין האזורים. הפרמטרים (אינרציה H, הספק סוללות לכל אזור, גודל התקלה, באיזה אזור ומתי,
קבועי זמן, קשיחות קווי החיבור...) נערכים ב**חלון דו-שיח**: לחיצה כפולה על הבלוק ← שינוי ← Run.
סקופים מציגים תדר, זרימות בין אזורים, הספק סוללות וייצור; התוצאות נשמרות גם ל-workspace
(`f_Hz`, ‏`ptie_MW`, ‏`pbess_MW`, ‏`pgov_MW`).

אותן משוואות ממומשות גם ב-`freq_sim` (רץ גם בלי Simulink ובאוקטב), לבדיקה ולהשוואה:
```matlab
FP = freq_params(); o = freq_sim(FP, 'Pbess_MW', [0 500 0], 'dP_MW', [0 0 1000]);
plot(o.t, o.f_Hz)
```
תוצאות לדוגמה (ניתוק יחידה של 575 MW):
| מצב | שפל תדר |
|---|---|
| 2025, שיא ערב | ‏49.72 Hz |
| 2025 + סוללה 500 MW במרכז | ‏49.86 Hz |
| 2030, צהרי אביב, בלי סוללות (אינרציה נמוכה) | ‏48.75 Hz – מתחת לסף ניתוק העומסים |
| 2030, צהרי אביב, עם הסוללות של התרחיש | ‏49.90 Hz |

בשעת השיא של 2025 התדר לא חוזר בדיוק ל-50 Hz: הרזרבה המסתובבת בצפון (כ-460 MW) קטנה מהיחידה שנותקה,
ובבקרת tie-line bias האזורים האחרים לא משלימים את החוסר – ממצא אמיתי של המודל.

> לא הייתה לי אפשרות להריץ MATLAB/Simulink בסביבה שבה הקוד נכתב. המחוללים משתמשים בבלוקים סטנדרטיים
> ומאתרים את בלוקי Simscape לפי שם; אם פרמטר לא נקבע בגרסה שלך תוצג אזהרה עם הרשימה. שאר הקוד נבדק ב-Octave.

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
