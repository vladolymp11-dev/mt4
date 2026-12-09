//+------------------------------------------------------------------+
//|                                   Delta_Fusion__sonnet__006.mq4  |
//|   ASG Delta Fusion - индикатор дельты объёма для MT4             |
//|                                                                  |
//|   Объединяет ASG_Delta_Oscillator_Pro (004) и расчёт дельты из   |
//|   советника TCPC. Что нового относительно 004:                   |
//|   - классификация тика по Bid И Ask (как в TCPC), вес одной       |
//|     стороны, carry на плоском тике, состояние не сбрасывается на |
//|     новом баре                                                   |
//|   - реальная дельта ЗАКРЫТЫХ баров пишется в файл и возвращается |
//|     после перезапуска (в 004 история всегда была OHLC-прокси)    |
//|   - coverage: бар "оценка" (точка на нуле) или "реальный"         |
//|   - CVD считается всегда; дивергенция работает и при ShowCVD=off |
//|   - сигналы BUY/SELL в буферах 0/1 для моста                      |
//|     UniversalBufferSignalBridge (EMPTY_VALUE = нет сигнала)       |
//|   - аномалии: среднее+k*std либо медиана+k*MAD                    |
//|   В MT4 нет реального объёма и тиковой истории: дельта измеряется |
//|   в тиках и копится только пока индикатор/терминал работают.      |
//|   v5.01: ключи GV кэшируются в OnInit; холодный старт ресинхронизи- |
//|   рует Bid/Ask; чтение хранилища с FILE_SHARE и защитой от потери   |
//|   данных; запись не затирает лучшее покрытие; быстрая медиана      |
//|   (ArraySort); алерт аномалии только на реальном баре.             |
//|   v5.02: стрелки сигналов на основном графике; перезапуск между     |
//|   барами сохраняет реальную часть дельты; новый сигнал C            |
//|   "лесенка дельты" (3 бара подряд: рост от минуса / падение от плюса)|
//|   v5.03: стрелки разных сигналов различаются формой, размером и    |
//|   буквой (A поглощение, B дивергенция, C лесенка), подсказка на     |
//|   наведение; совпадение оснований = стрелка крупнее.               |
//|   v5.04: буквы вплотную к острию стрелки (зазор не зависит от масштаба)|
//|   v5.05: свечные сигналы Momentum / Stochastic %K и %D / CCI(6), CCI(14) |
//|   встроены в индикатор: стрелки объектами на основном графике (только    |
//|   закрытые свечи), фильтр по дельте этого же индикатора. Входы CS_* - в  |
//|   конце списка, порядок входов для моста не меняется.                    |
//|   v5.06: режим "Общий сигнал" (входы CMB_* в конце списка): один сигнал  |
//|   из оснований, отмеченных галочками (A, B, C, Momentum, %K, %D, CCI1,  |
//|   CCI2) - совпали на одном баре и в одну сторону. В этом режиме общий   |
//|   сигнал заменяет отдельные стрелки, алерты и буферы 0/1.               |
//|   v5.07: обязательный фильтр свечных сигналов по дельте убран: он   |
//|   включается отдельно для каждого вида (CS_DeltaMom, CS_DeltaStochK, |
//|   CS_DeltaStochD, CS_DeltaCci1, CS_DeltaCci2), по умолчанию выключен. |
//|   v5.08: свечные сигналы MACD (быстрая = основная линия, медленная = |
//|   сигнальная; как %K и %D), отступы стрелок в пикселях: вплотную к   |
//|   свече и друг к другу (CS_ArrowGapPx, CS_ArrowStepPx).              |
//|   v5.09: все стрелки серые, цветные только те, что согласуются с    |
//|   дельтой бара (GrayCandleArrows, GrayAbcArrows, GrayArrowColor;     |
//|   условие согласия - CS_DeltaMode).                                   |
//|   v5.10: свечной сигнал "RSI-тренд" (индикатор рси_тренд): BUY на  |
//|   медвежьей свече, SELL на бычьей; фильтры RSI быстрый/медленный,  |
//|   Momentum, Stochastic (входы RT_*, в конце списка). Подчиняется   |
//|   правилам дельты (CS_DeltaRsiTrend, CS_DeltaMode, усиление, серые |
//|   стрелки) и входит в общий сигнал (CMB_UseRsiTrend, бит 1024).    |
//|   v5.11: у RSI-тренда свой фильтр закрытия свечи RT_CloseFilter    |
//|   (по умолчанию выкл.); CS_CloseFilter на него больше не действует.|
//+------------------------------------------------------------------+
#property copyright "ASG Delta Fusion"
#property version   "5.11"
#property strict
#property indicator_separate_window
#property indicator_buffers 8

//--- 0: BUY-стрелка (для моста: BuyBuffers = 0)
#property indicator_type1   DRAW_ARROW
#property indicator_color1  clrLime
#property indicator_width1  2
#property indicator_label1  "BUY signal"
//--- 1: SELL-стрелка (для моста: SellBuffers = 1)
#property indicator_type2   DRAW_ARROW
#property indicator_color2  clrRed
#property indicator_width2  2
#property indicator_label2  "SELL signal"
//--- 2: Delta bull
#property indicator_type3   DRAW_HISTOGRAM
#property indicator_color3  clrLime
#property indicator_width3  4
#property indicator_label3  "Delta Bull"
//--- 3: Delta bull, аномалия
#property indicator_type4   DRAW_HISTOGRAM
#property indicator_color4  clrYellow
#property indicator_width4  4
#property indicator_label4  "Delta Bull Anomaly"
//--- 4: Delta bear
#property indicator_type5   DRAW_HISTOGRAM
#property indicator_color5  clrOrangeRed
#property indicator_width5  4
#property indicator_label5  "Delta Bear"
//--- 5: Delta bear, аномалия
#property indicator_type6   DRAW_HISTOGRAM
#property indicator_color6  clrMagenta
#property indicator_width6  4
#property indicator_label6  "Delta Bear Anomaly"
//--- 6: CVD
#property indicator_type7   DRAW_LINE
#property indicator_color7  clrSilver
#property indicator_width7  1
#property indicator_label7  "CVD"
//--- 7: маркер "бар - оценка" (точка на нулевой линии)
#property indicator_type8   DRAW_ARROW
#property indicator_color8  clrDimGray
#property indicator_width8  1
#property indicator_label8  "Estimated bar"

enum ENUM_TICK_CLASSIFY { TC_BID_ASK = 0, TC_BID_ONLY = 1 };
enum ENUM_CVD_RESET     { CVD_RESET_NONE = 0, CVD_RESET_DAILY = 1, CVD_RESET_SESSION = 2 };
enum ENUM_ANOMALY_METHOD{ AN_STD = 0, AN_MAD = 1 };
enum ENUM_RT_STOCH_LINE
{
   RT_STOCH_MAIN   = 0,   // основная линия (%K)
   RT_STOCH_SIGNAL = 1    // сигнальная линия (%D)
};
enum ENUM_CS_DELTA
{
   CSD_SIGN_OR_CHANGE = 0,   // знак ИЛИ изменение к предыдущему бару
   CSD_SIGN_ONLY      = 1,   // только знак (BUY: дельта > 0, SELL: дельта < 0)
   CSD_CHANGE_ONLY    = 2    // обязательное изменение (BUY: дельта растёт, SELL: убывает); знак усиливает стрелку (CS_DeltaBoost)
};

//--- Входы. ПОРЯДОК ВАЖЕН: мост (iCustom) передаёт только первые числовые входы по порядку.
input int    InstanceRole           = 0;           // 0 = индикатор на графике; 1 = помощник для iCustom (ничего не пишет: файлы/GV/объекты/алерты отключены)
input ENUM_TICK_CLASSIFY TickClassify = TC_BID_ASK; // Классификация тика: Bid+Ask (как в TCPC) или только Bid (как в 004)
input double SingleSideWeight       = 0.7;         // Bid+Ask: доля объёма в сторону движения, если сдвинулась только одна сторона (остаток 50/50)
input bool   CarryOnFlatTick        = true;        // На плоском/спредовом тике брать направление предыдущего
input bool   PersistLiveBar         = true;        // Восстанавливать дельту живого бара после перезапуска (GlobalVariables)
input int    PersistEveryNTicks     = 5;           // Раз в сколько вызовов сохранять состояние живого бара
input bool   PersistClosedBars      = true;        // Хранить реальную дельту закрытых баров в файле
input int    StoreMaxBars           = 5000;        // Максимум баров в файле (старейшие вытесняются)
input double MinCoverage            = 0.90;        // Доля реально увиденных тиков, начиная с которой бар считается реальным
input bool   ShowCVD                = false;       // Показывать линию CVD (масштаб окна подстраивается под неё)
input ENUM_CVD_RESET CVDResetMode   = CVD_RESET_DAILY; // Сброс CVD: нет / по дням / по сессиям
input int    AsiaOpenHour           = 0;           // Час открытия Азии (серверное время), режим Session
input int    LondonOpenHour         = 8;           // Час открытия Лондона
input int    NewYorkOpenHour        = 13;          // Час открытия Нью-Йорка
input int    AnomalyLookback        = 20;          // Баров для порога аномалии
input double AnomalyK               = 2.0;         // Порог: среднее + K*std (или медиана + K*MAD)
input ENUM_ANOMALY_METHOD AnomalyMethod = AN_STD;  // Метод порога аномалии
input bool   EnableSignals          = true;        // Стрелки BUY/SELL в буферах 0/1
input bool   SigAbsorption          = true;        // Сигнал "поглощение": новый экстремум + дельта против него
input bool   SigDivergence          = true;        // Сигнал "дивергенция цена/CVD" по фракталам
input int    SignalLookback         = 5;           // Поглощение: окно нового экстремума, баров
input double SignalMinDeltaPct      = 10.0;        // Поглощение: минимум |дельта|/объём, %
input bool   SignalNeedAnomaly      = false;       // Поглощение: требовать аномальную дельту
input bool   SignalsOnEstimated     = false;       // Разрешить сигналы на барах-оценках (прокси по OHLC)
input bool   SignalPreviewBar0      = false;       // Предварительный сигнал на текущем баре (перерисовывается)
input int    DivergenceFractalRange = 2;           // Баров с каждой стороны для фрактала
input int    DivergenceLookbackBars = 300;         // Дивергенция: на сколько баров назад искать прошлый фрактал
input int    SignalHistoryBars      = 1500;        // Сигналы считать не глубже, баров от последнего
input bool   EnableAnomalyAlerts    = true;        // Алерт при аномальной дельте живого бара
input bool   EnableSignalAlerts     = true;        // Алерт при новом сигнале
input bool   ShowInfoPanel          = true;        // Инфопанель в окне индикатора
input bool   ArrowsOnMainChart      = true;        // Стрелки сигналов рисовать на основном графике (буферы 0/1 для моста остаются)
input double ArrowOffsetPct         = 40.0;        // Отступ стрелки от свечи, % среднего диапазона последних 14 баров
input bool   SigDecay               = true;        // Сигнал "лесенка дельты": 3 бара подряд, дельта ступенчато растёт от минуса (BUY) / падает от плюса (SELL)
input double DecayMinStartPct       = 10.0;        // Лесенка: минимум |дельта|/объём первого (старшего) бара, %
input double DecayMinStepPct        = 10.0;        // Лесенка: минимальный шаг между барами, % от |дельты| первого бара
input bool   DecayFirstOnly         = true;        // Лесенка: одна стрелка на лесенку (не повторять, пока она продолжается)
input int    ArrowCodeA             = 233;         // Стрелка A "поглощение": код Wingdings вверх (вниз = код+1)
input int    ArrowCodeB             = 241;         // Стрелка B "дивергенция": код Wingdings вверх (вниз = код+1)
input int    ArrowCodeC             = 225;         // Стрелка C "лесенка": код Wingdings вверх (вниз = код+1)
input int    ArrowSizeA             = 2;           // Размер стрелки A, 1..5
input int    ArrowSizeB             = 4;           // Размер стрелки B, 1..5
input int    ArrowSizeC             = 3;           // Размер стрелки C, 1..5 (за каждое совпавшее основание размер +1, максимум 5)
input color  ArrowBuyColor          = clrLime;     // Цвет стрелок BUY
input color  ArrowSellColor         = clrRed;      // Цвет стрелок SELL
input bool   ArrowShowLabels        = true;        // Подписывать стрелку буквами оснований (A, B, C)

//--- Свечные сигналы Momentum / Stochastic / MACD / CCI. В конце списка: порядок входов для моста не меняется.
//--- BUY: медвежья свеча и индикатор на ней выше, чем на предыдущей; SELL: бычья свеча и индикатор ниже.
//--- Стрелки рисуются объектами на основном графике (нужен ArrowsOnMainChart = true), только по закрытым свечам.
input bool   CS_Enable              = true;        // Свечные сигналы: включить
//--- Фильтр по дельте - отдельно для каждого вида свечного сигнала (выкл. = сигнал от дельты не зависит). Условие - CS_DeltaMode.
input bool   CS_DeltaMom            = false;       // Momentum: фильтр по дельте
input bool   CS_DeltaStochK         = false;       // Stochastic %K: фильтр по дельте
input bool   CS_DeltaStochD         = false;       // Stochastic %D: фильтр по дельте
input bool   CS_DeltaMacdFast       = false;       // MACD быстрая: фильтр по дельте
input bool   CS_DeltaMacdSlow       = false;       // MACD медленная: фильтр по дельте
input bool   CS_DeltaCci1           = false;       // CCI #1: фильтр по дельте
input bool   CS_DeltaCci2           = false;       // CCI #2: фильтр по дельте
input ENUM_CS_DELTA CS_DeltaMode    = CSD_CHANGE_ONLY; // Свечные сигналы: условие по дельте для видов с включённым фильтром (CHANGE_ONLY = рост для BUY / убывание для SELL)
input bool   CS_DeltaBoost          = true;        // Свечные сигналы: усиление - стрелки крупнее на 1, если знак дельты совпадает (BUY: дельта > 0, SELL: дельта < 0; смена знака тоже сюда)
input bool   CS_CloseFilter         = true;        // Свечные сигналы: закрытие свечи не за High/Low предыдущей свечи (кроме RSI-тренда: у него RT_CloseFilter)
input bool   CS_UseMomentum         = true;        // Momentum: показывать сигналы
input int    CS_MomentumPeriod      = 14;          // Momentum: период
input ENUM_APPLIED_PRICE CS_AppliedPrice = PRICE_CLOSE; // Momentum: цена
input bool   CS_UseStoch            = true;        // Stochastic быстрый (%K): показывать сигналы
input bool   CS_UseStochSlow        = true;        // Stochastic медленный (%D): показывать сигналы
input int    CS_StochK              = 5;           // Stochastic: период %K
input int    CS_StochD              = 3;           // Stochastic: период %D (сигнальная линия)
input int    CS_StochSlowing        = 3;           // Stochastic: замедление
input ENUM_MA_METHOD CS_StochMethod = MODE_SMA;    // Stochastic: метод усреднения
input ENUM_STO_PRICE CS_StochField  = STO_LOWHIGH; // Stochastic: цены (LOWHIGH = Low/High, CLOSECLOSE = Close/Close)
input bool   CS_UseMacdFast         = true;        // MACD быстрая (основная линия): показывать сигналы
input bool   CS_UseMacdSlow         = true;        // MACD медленная (сигнальная линия): показывать сигналы
input int    CS_MacdFast            = 12;          // MACD: период быстрой EMA
input int    CS_MacdSlow            = 26;          // MACD: период медленной EMA
input int    CS_MacdSignal          = 9;           // MACD: период сигнальной линии
input ENUM_APPLIED_PRICE CS_MacdPrice = PRICE_CLOSE; // MACD: цена
input bool   CS_UseCci1             = true;        // CCI #1: показывать сигналы
input int    CS_Cci1Period          = 6;           // CCI #1: период
input bool   CS_UseCci2             = true;        // CCI #2: показывать сигналы
input int    CS_Cci2Period          = 14;          // CCI #2: период
input ENUM_APPLIED_PRICE CS_CciPrice = PRICE_TYPICAL; // CCI: цена (для обоих)
input int    CS_ArrowGapPx          = 1;           // Свечные сигналы: отступ первой стрелки от свечи, пикселей (0 = вплотную)
input int    CS_ArrowStepPx         = 20;          // Свечные сигналы: шаг между стрелками, если сигналы совпали, пикселей (меньше = плотнее)
input int    CS_ArrowSize           = 1;           // Свечные сигналы: размер стрелок 1..5
input bool   CS_Alerts              = false;       // Свечные сигналы: алерт по закрытой свече (учитывает EnableSignalAlerts)

//--- Режим "Общий сигнал". В конце списка: порядок входов для моста не меняется (мост передаёт только первые входы: для него действуют значения по умолчанию).
//--- Вместо отдельных стрелок/алертов/буферов 0-1 работает ОДИН общий сигнал: он есть на баре, когда в одну сторону совпали основания,
//--- отмеченные галочками ниже. Тогда SigAbsorption/SigDivergence/SigDecay и CS_Enable/CS_Use* не действуют (выбор здесь);
//--- параметры самих сигналов (SignalLookback, Decay*, периоды и фильтры CS_*) остаются прежними. Свечные основания - только по закрытым барам.
input bool   CMB_Enable             = false;       // Общий сигнал: включить режим
input bool   CMB_UseA               = true;        // Общий сигнал, основание A: поглощение
input bool   CMB_UseB               = true;        // Общий сигнал, основание B: дивергенция цена/CVD
input bool   CMB_UseC               = false;       // Общий сигнал, основание C: лесенка дельты
input bool   CMB_UseMom             = false;       // Общий сигнал, свечное основание: Momentum
input bool   CMB_UseStochK          = false;       // Общий сигнал, свечное основание: Stochastic %K
input bool   CMB_UseStochD          = false;       // Общий сигнал, свечное основание: Stochastic %D
input bool   CMB_UseCci1            = false;       // Общий сигнал, свечное основание: CCI #1
input bool   CMB_UseCci2            = false;       // Общий сигнал, свечное основание: CCI #2
input bool   CMB_UseMacdFast        = false;       // Общий сигнал, свечное основание: MACD быстрая
input bool   CMB_UseMacdSlow        = false;       // Общий сигнал, свечное основание: MACD медленная
input int    CMB_MinMatch           = 0;           // Общий сигнал: сколько отмеченных оснований должны совпасть (0 = все, 1 = любое)
input int    CMB_ArrowCode          = 233;         // Общий сигнал: код Wingdings стрелки вверх (вниз = код+1)
input int    CMB_ArrowSize          = 5;           // Общий сигнал: размер стрелки, 1..5 (цвета - ArrowBuyColor / ArrowSellColor)

//--- Цвет стрелок на основном графике по согласию с дельтой бара (условие - CS_DeltaMode). В конце списка: порядок входов для моста не меняется.
input bool   GrayCandleArrows       = true;        // Свечные сигналы: стрелки серые, цветные - только когда дельта бара согласуется с сигналом
input bool   GrayAbcArrows          = true;        // Сигналы A/B/C и общий сигнал: стрелки серые, цветные - только когда дельта бара согласуется с сигналом
input color  GrayArrowColor         = clrGray;     // Цвет стрелок, не согласованных с дельтой

//--- Свечной сигнал "RSI-тренд" (логика индикатора рси_тренд). В конце списка: порядок входов для моста не меняется.
//--- BUY: медвежья свеча, SELL: бычья; плюс отмеченные фильтры RT_* (RSI быстрый/медленный, Momentum, Stochastic) на этой свече против предыдущей.
//--- Правила дельты те же, что у других свечных сигналов: CS_DeltaRsiTrend + CS_DeltaMode (фильтр), CS_DeltaBoost (стрелка крупнее), GrayCandleArrows (серая). Фильтр закрытия свечи у него свой: RT_CloseFilter (по умолчанию выкл.; CS_CloseFilter на него не действует).
//--- В общем сигнале участвует как основание CMB_UseRsiTrend (бит 1024). Стрелки - объекты на основном графике, только по закрытым свечам.
input bool   CS_UseRsiTrend         = true;        // RSI-тренд: показывать сигналы
input bool   CS_DeltaRsiTrend       = false;       // RSI-тренд: фильтр по дельте
input bool   CMB_UseRsiTrend        = false;       // Общий сигнал, свечное основание: RSI-тренд
input bool   RT_UseRsi              = true;        // RSI-тренд: фильтр RSI (BUY: быстрый RSI >= медленного, SELL: <=)
input int    RT_RsiFast             = 7;           // RSI-тренд: период быстрого RSI
input int    RT_RsiSlow             = 14;          // RSI-тренд: период медленного RSI
input bool   RT_UseMom              = true;        // RSI-тренд: фильтр Momentum (BUY: Momentum свечи > предыдущей, SELL: <)
input int    RT_MomPeriod           = 14;          // RSI-тренд: период Momentum
input bool   RT_UseStoch            = true;        // RSI-тренд: фильтр Stochastic (BUY: линия свечи > предыдущей, SELL: <)
input int    RT_StochK              = 5;           // RSI-тренд: период %K
input int    RT_StochD              = 3;           // RSI-тренд: период %D
input int    RT_StochSlowing        = 3;           // RSI-тренд: замедление
input ENUM_RT_STOCH_LINE RT_StochLine = RT_STOCH_MAIN; // RSI-тренд: линия стохастика для сравнения
input bool   RT_CloseFilter         = false;       // RSI-тренд: закрытие свечи не за High/Low предыдущей свечи (выкл. = как в рси_тренд)

//--- Буферы
double BufBuy[];       // 0
double BufSell[];      // 1
double BufBull[];      // 2
double BufBullAn[];    // 3
double BufBear[];      // 4
double BufBearAn[];    // 5
double BufCVD[];       // 6
double BufEst[];       // 7
double BufDelta[];     // 8 расчётный: дельта бара
double BufCov[];       // 9 расчётный: coverage 0..1
double BufCvdAll[];    // 10 расчётный: CVD без сброса
double BufCvdBase[];   // 11 расчётный: база сброса для показа CVD

#define IND_NAME        "ASG Delta Fusion"
#define OBJ_PREFIX      "ASGDF_"
#define TOTAL_BUFFERS   12
#define MIN_BARS        10
#define STORE_MAGIC     4153.0
#define STORE_VERSION   1.0

//--- Состояние живого бара и классификатора
datetime g_liveBar        = 0;      // время живого бара, к которому относятся накопители
int      g_prevTV         = 0;      // сколько тиков (tick_volume) уже учтено
double   g_buy            = 0.0;    // накопленный объём покупок живого бара
double   g_sell           = 0.0;    // накопленный объём продаж живого бара
double   g_realTicks      = 0.0;    // тиков, реально увиденных индикатором (числитель coverage)
double   g_lastBid        = 0.0;
double   g_lastAsk        = 0.0;
int      g_dir            = 0;      // 1 покупки, -1 продажи, 0 неизвестно
bool     g_stateWarm      = false;  // известны ли lastBid/lastAsk
int      g_persistCounter = 0;
datetime g_alertAnomalyBar = 0;
datetime g_alertSignalBar  = 0;
int      g_alertSignalDir  = 0;
bool     g_isHelper       = false;
bool     g_mainArrows     = false;  // стрелки сигналов объектами на основном графике
string   g_shortName      = IND_NAME;
int      g_csNeed         = 0;      // сколько баров "позади" нужно свечным сигналам
int      g_csBoost        = 0;      // +1 к размеру стрелок текущего сигнала, если знак дельты совпал
bool     g_csGray         = false;   // стрелки текущего свечного сигнала серые: дельта бара не согласуется с сигналом
int      g_cmbSel         = 0;      // режим общего сигнала: выбранные основания (биты: 1=A, 2=B, 4=C, 8=Momentum, 16=%K, 32=%D, 64=CCI1, 128=CCI2, 256=MACD быстрая, 512=MACD медленная, 1024=RSI-тренд)
int      g_cmbCount       = 0;      // сколько оснований выбрано
int      g_cmbBuy         = 0;      // основания, сработавшие на текущем баре в сторону BUY (те же биты)
int      g_cmbSell        = 0;      // основания, сработавшие на текущем баре в сторону SELL

//--- Хранилище закрытых баров (отсортировано по времени по возрастанию)
double   g_stTime[];
double   g_stBuy[];
double   g_stSell[];
double   g_stCov[];
int      g_stCount        = 0;
bool     g_stDirty        = false;
bool     g_stCapWarned    = false;
string   g_storeFile      = "";
bool     g_stNoSave       = false;  // файл есть, но прочитать не удалось: не перезаписываем его
string   g_gvPrefix       = "";     // префикс ключей GlobalVariable (фиксируется в OnInit)

int IMax(const int a, const int b) { return(a > b ? a : b); }
int IMin(const int a, const int b) { return(a < b ? a : b); }

//+------------------------------------------------------------------+
//| Имена: безопасный символ, ключи GlobalVariable, файл хранилища   |
//+------------------------------------------------------------------+
string SafeSymbol()
{
   string s = _Symbol;
   string r = "";
   int n = StringLen(s);
   for(int i = 0; i < n && i < 30; i++)
   {
      ushort ch = (ushort)StringGetCharacter(s, i);
      bool ok = ((ch >= '0' && ch <= '9') || (ch >= 'A' && ch <= 'Z') || (ch >= 'a' && ch <= 'z') ||
                 ch == '.' || ch == '_' || ch == '-');
      r += (ok ? ShortToString(ch) : "_");
   }
   return(r);
}

// Префикс фиксируется в OnInit: в OnDeinit при смене символа/ТФ _Symbol/_Period могли бы уже быть новыми.
string GvKey(const string suffix)
{
   if(g_gvPrefix == "")
      g_gvPrefix = "ASGDF_" + SafeSymbol() + "_" + IntegerToString((int)_Period) + "_";
   return(g_gvPrefix + suffix);
}

double GvGet(const string suffix, const double def)
{
   string k = GvKey(suffix);
   if(GlobalVariableCheck(k))
      return(GlobalVariableGet(k));
   return(def);
}

//+------------------------------------------------------------------+
//| Хранилище реальной дельты закрытых баров (в памяти)               |
//+------------------------------------------------------------------+
void StoreReset()
{
   g_stCount     = 0;
   g_stDirty     = false;
   g_stCapWarned = false;
   g_stNoSave    = false;
   ArrayResize(g_stTime, 0);
   ArrayResize(g_stBuy,  0);
   ArrayResize(g_stSell, 0);
   ArrayResize(g_stCov,  0);
}

// Первый индекс с time >= t.
int StoreLowerBound(const double t)
{
   int lo = 0, hi = g_stCount;
   while(lo < hi)
   {
      int mid = (lo + hi) / 2;
      if(g_stTime[mid] < t) lo = mid + 1;
      else                  hi = mid;
   }
   return(lo);
}

int StoreFind(const datetime t)
{
   double td = (double)t;
   int p = StoreLowerBound(td);
   if(p < g_stCount && g_stTime[p] == td)
      return(p);
   return(-1);
}

void StoreEnsureCapacity()
{
   if(ArraySize(g_stTime) > g_stCount)
      return;
   int ns = g_stCount + 256;
   ArrayResize(g_stTime, ns);
   ArrayResize(g_stBuy,  ns);
   ArrayResize(g_stSell, ns);
   ArrayResize(g_stCov,  ns);
}

void StoreInsert(const datetime t, const double buy, const double sell, const double cov)
{
   double td  = (double)t;
   int    pos = StoreLowerBound(td);
   if(pos < g_stCount && g_stTime[pos] == td)
   {
      if(cov + 1e-9 < g_stCov[pos])
         return;                              // уже есть запись с лучшим покрытием (другой экземпляр) - не ухудшаем
      g_stBuy[pos] = buy; g_stSell[pos] = sell; g_stCov[pos] = cov;
      g_stDirty = true;
      return;
   }

   int cap = IMax(100, StoreMaxBars);
   if(g_stCount >= cap)
   {
      // Вытесняем старейшие записи и один раз сообщаем об этом (без тихой потери данных).
      int drop = g_stCount - cap + 1;
      for(int k = 0; k < g_stCount - drop; k++)
      {
         g_stTime[k] = g_stTime[k + drop]; g_stBuy[k] = g_stBuy[k + drop];
         g_stSell[k] = g_stSell[k + drop]; g_stCov[k] = g_stCov[k + drop];
      }
      g_stCount -= drop;
      pos = StoreLowerBound(td);
      if(!g_stCapWarned)
      {
         g_stCapWarned = true;
         Print(IND_NAME, ": хранилище закрытых баров достигло StoreMaxBars=", cap, ", старейшие записи вытесняются.");
      }
   }

   StoreEnsureCapacity();
   for(int k = g_stCount; k > pos; k--)
   {
      g_stTime[k] = g_stTime[k - 1]; g_stBuy[k] = g_stBuy[k - 1];
      g_stSell[k] = g_stSell[k - 1]; g_stCov[k] = g_stCov[k - 1];
   }
   g_stTime[pos] = td; g_stBuy[pos] = buy; g_stSell[pos] = sell; g_stCov[pos] = cov;
   g_stCount++;
   g_stDirty = true;
}

//+------------------------------------------------------------------+
//| Файл хранилища: [magic, version, count] + count*[time,buy,sell,cov] |
//| Все значения double. Запись атомарная: .tmp + FileMove.           |
//+------------------------------------------------------------------+
void StoreLoad()
{
   StoreReset();
   if(!PersistClosedBars)
      return;
   int h = FileOpen(g_storeFile, FILE_READ | FILE_BIN | FILE_SHARE_READ | FILE_SHARE_WRITE);
   if(h == INVALID_HANDLE)
   {
      if(FileIsExist(g_storeFile))
      {
         g_stNoSave = true;                // файл существует, но занят/недоступен: не затираем его пустым состоянием
         Print(IND_NAME, ": файл ", g_storeFile, " не удалось открыть (ошибка ", GetLastError(),
               "), запись хранилища отключена до перезапуска индикатора.");
      }
      return;                              // файла ещё нет - нормально
   }
   long size = (long)FileSize(h);
   if(size < 24)
   {
      FileClose(h);
      return;
   }
   double magic = FileReadDouble(h, DOUBLE_VALUE);
   double ver   = FileReadDouble(h, DOUBLE_VALUE);
   double cnt   = FileReadDouble(h, DOUBLE_VALUE);
   if(magic != STORE_MAGIC || ver != STORE_VERSION || !MathIsValidNumber(cnt) || cnt < 0.0)
   {
      Print(IND_NAME, ": файл ", g_storeFile, " имеет неизвестный формат и будет перезаписан.");
      FileClose(h);
      return;
   }
   long maxByFile = (size - 24) / 32;
   long n = (long)cnt;
   if(n > maxByFile) n = maxByFile;
   if(n > 5000000)   n = 5000000;

   ArrayResize(g_stTime, (int)n);
   ArrayResize(g_stBuy,  (int)n);
   ArrayResize(g_stSell, (int)n);
   ArrayResize(g_stCov,  (int)n);

   double prevT = 0.0;
   int    got   = 0;
   for(long i = 0; i < n; i++)
   {
      double t = FileReadDouble(h, DOUBLE_VALUE);
      double b = FileReadDouble(h, DOUBLE_VALUE);
      double s = FileReadDouble(h, DOUBLE_VALUE);
      double c = FileReadDouble(h, DOUBLE_VALUE);
      bool ok = (MathIsValidNumber(t) && MathIsValidNumber(b) && MathIsValidNumber(s) && MathIsValidNumber(c) &&
                 t > prevT && b >= 0.0 && s >= 0.0 && c >= 0.0 && c <= 1.0);
      if(!ok)
         break;                           // дальше данным не верим
      g_stTime[got] = t; g_stBuy[got] = b; g_stSell[got] = s; g_stCov[got] = c;
      prevT = t;
      got++;
   }
   FileClose(h);
   g_stCount = got;
   g_stDirty = false;
}

bool StoreSave()
{
   if(g_isHelper || !PersistClosedBars || !g_stDirty)
      return(true);
   if(g_stNoSave)
      return(false);
   FolderCreate("ASGDelta");
   string tmp = g_storeFile + ".tmp";
   int h = FileOpen(tmp, FILE_WRITE | FILE_BIN);
   if(h == INVALID_HANDLE)
   {
      Print(IND_NAME, ": не удалось открыть ", tmp, " для записи, ошибка ", GetLastError());
      return(false);
   }
   FileWriteDouble(h, STORE_MAGIC);
   FileWriteDouble(h, STORE_VERSION);
   FileWriteDouble(h, (double)g_stCount);
   for(int i = 0; i < g_stCount; i++)
   {
      FileWriteDouble(h, g_stTime[i]);
      FileWriteDouble(h, g_stBuy[i]);
      FileWriteDouble(h, g_stSell[i]);
      FileWriteDouble(h, g_stCov[i]);
   }
   FileFlush(h);
   FileClose(h);
   if(!FileMove(tmp, 0, g_storeFile, FILE_REWRITE))
   {
      Print(IND_NAME, ": не удалось заменить ", g_storeFile, ", ошибка ", GetLastError());
      FileDelete(tmp);
      return(false);
   }
   g_stDirty = false;
   return(true);
}

//+------------------------------------------------------------------+
//| Живой бар: сохранение/восстановление через GlobalVariables       |
//+------------------------------------------------------------------+
void LiveSave()
{
   if(g_isHelper || !PersistLiveBar)
      return;
   GlobalVariableSet(GvKey("bt"),  (double)g_liveBar);
   GlobalVariableSet(GvKey("buy"), g_buy);
   GlobalVariableSet(GvKey("sell"), g_sell);
   GlobalVariableSet(GvKey("tv"),  (double)g_prevTV);
   GlobalVariableSet(GvKey("rt"),  g_realTicks);
   GlobalVariableSet(GvKey("bid"), g_lastBid);
   GlobalVariableSet(GvKey("ask"), g_lastAsk);
   GlobalVariableSet(GvKey("dir"), (double)g_dir);
}

// Состояние классификатора (bid/ask/dir) восстанавливается всегда: оно не привязано к бару.
// Накопители бара - только если сохранённый бар совпадает с текущим. true = накопители восстановлены.
bool LiveRestore(const datetime barTime)
{
   if(!PersistLiveBar)
      return(false);
   double sb = GvGet("bid", 0.0);
   double sa = GvGet("ask", 0.0);
   if(sb > 0.0)
   {
      g_lastBid   = sb;
      g_lastAsk   = sa;
      g_dir       = (int)GvGet("dir", 0.0);
      g_stateWarm = true;
   }
   string kbt = GvKey("bt");
   if(!GlobalVariableCheck(kbt))
      return(false);
   if((datetime)GlobalVariableGet(kbt) != barTime)
      return(false);
   g_buy       = GvGet("buy", 0.0);
   g_sell      = GvGet("sell", 0.0);
   g_prevTV    = (int)GvGet("tv", 0.0);
   g_realTicks = GvGet("rt", 0.0);
   if(g_buy < 0.0 || g_sell < 0.0 || g_prevTV < 0 || g_realTicks < 0.0)
   {
      g_buy = 0.0; g_sell = 0.0; g_prevTV = 0; g_realTicks = 0.0;
      return(false);
   }
   return(true);
}

//+------------------------------------------------------------------+
//| Сброс всего состояния (OnInit): глобалы MQL не обнуляются при     |
//| смене символа/периода/параметров, поэтому сбрасываем явно.        |
//+------------------------------------------------------------------+
void ResetState()
{
   g_liveBar         = 0;
   g_prevTV          = 0;
   g_buy             = 0.0;
   g_sell            = 0.0;
   g_realTicks       = 0.0;
   g_lastBid         = 0.0;
   g_lastAsk         = 0.0;
   g_dir             = 0;
   g_stateWarm       = false;
   g_persistCounter  = 0;
   g_alertAnomalyBar = 0;
   g_alertSignalBar  = 0;
   g_alertSignalDir  = 0;
   StoreReset();
}

//+------------------------------------------------------------------+
//| Прокси-доля покупок по OHLC (та же формула, что в 004 и в TCPC)   |
//+------------------------------------------------------------------+
double ProxyBuyFraction(const double o, const double h, const double l, const double c)
{
   double b, s;
   if(c >= o) { b = (h - l) + (c - o); s = (h - c) + (o - l); }
   else       { b = (h - o) + (c - l); s = (h - l) + (o - c); }
   double sum = b + s;
   if(sum <= 0.0)
      return(0.5);
   double f = b / sum;
   if(f < 0.0) f = 0.0;
   if(f > 1.0) f = 1.0;
   return(f);
}

// n единиц: доля w - в сторону dir, остаток поровну (DeltaAddUnits из TCPC).
void AddUnits(const double n, const int dir, const double w)
{
   if(n <= 0.0)
      return;
   double primary = n * w;
   double rest    = n - primary;
   if(dir > 0)      g_buy  += primary;
   else if(dir < 0) g_sell += primary;
   else             rest = n;
   g_buy  += rest / 2.0;
   g_sell += rest / 2.0;
}

int Sign3(const double d, const double tol)
{
   if(d >  tol) return(1);
   if(d < -tol) return(-1);
   return(0);
}

//+------------------------------------------------------------------+
//| Классификация движения котировок с прошлого вызова и добавление   |
//| n тиков в накопители живого бара. real=true: тики идут в coverage. |
//| false = нет котировки, ничего не сделано.                          |
//+------------------------------------------------------------------+
bool ClassifyAndAdd(const int n, const bool real)
{
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   if(bid <= 0.0)
      return(false);

   if(!g_stateWarm || g_lastBid <= 0.0)
   {
      g_lastBid   = bid;
      g_lastAsk   = ask;
      g_stateWarm = true;
   }

   double tol = _Point * 0.5;
   double sw  = MathMax(0.0, MathMin(1.0, SingleSideWeight));
   bool askValid = (ask > 0.0 && g_lastAsk > 0.0);
   double dBid = NormalizeDouble(bid - g_lastBid, _Digits);
   double dAsk = askValid ? NormalizeDouble(ask - g_lastAsk, _Digits) : 0.0;
   int sBid = Sign3(dBid, tol);
   int sAsk = Sign3(dAsk, tol);

   int    dir = 0;
   double w   = 1.0;
   if(TickClassify == TC_BID_ONLY || !askValid)
      dir = sBid;
   else if(sBid != 0 && sBid == sAsk)
      dir = sBid;
   else if(sBid != 0 && sAsk == 0)
   {
      dir = sBid; w = sw;
   }
   else if(sAsk != 0 && sBid == 0)
   {
      dir = sAsk; w = sw;
   }
   // Bid и Ask в разные стороны (спред) либо оба на месте: dir = 0

   if(dir != 0)
   {
      AddUnits((double)n, dir, w);
      g_dir = dir;
   }
   else if(CarryOnFlatTick && g_dir != 0)
      AddUnits((double)n, g_dir, 1.0);
   else
      AddUnits((double)n, 0, 0.0);

   if(real && n > 0)
      g_realTicks += (double)n;
   g_lastBid = bid;
   if(ask > 0.0)
      g_lastAsk = ask;
   return(true);
}

// Тики, пришедшие с прошлого вызова (по приращению tick_volume живого бара).
// real=false: тики пришли, пока индикатор не работал (после перезапуска) - в coverage не идут.
void LiveProcessTicks(const long tickVolume0, const bool real)
{
   int tv   = (int)tickVolume0;
   int diff = tv - g_prevTV;
   if(diff < 0)
   {
      // Сброс счётчика tick_volume (переподключение и т.п.): ресинк, накопленное не обнуляем.
      g_prevTV = tv;
      return;
   }
   if(diff == 0)
      return;
   if(ClassifyAndAdd(diff, real))
      g_prevTV = tv;
}

// Начало нового живого бара: накопители обнуляются, состояние классификатора ПЕРЕНОСИТСЯ.
void LiveBeginBar(const datetime barTime)
{
   g_liveBar        = barTime;
   g_prevTV         = 0;
   g_buy            = 0.0;
   g_sell           = 0.0;
   g_realTicks      = 0.0;
   g_persistCounter = 0;
}

// Холодный старт посреди бара: тики до старта делим по OHLC-прокси (не 50/50), в coverage они не входят.
void LiveColdStart(const long tickVolume0, const double o, const double h, const double l, const double c)
{
   int tv = (int)tickVolume0;
   double f = ProxyBuyFraction(o, h, l, c);
   g_buy       = (double)tv * f;
   g_sell      = (double)tv - g_buy;
   g_prevTV    = tv;
   g_realTicks = 0.0;
   // Bid/Ask всегда берём текущие: сохранённые в GV могли устареть (дни простоя) и исказили бы первый же тик.
   // Направление g_dir (carry) остаётся, если состояние было восстановлено.
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   if(bid > 0.0)
   {
      g_lastBid = bid;
      g_lastAsk = ask;
      if(!g_stateWarm)
         g_dir = 0;
      g_stateWarm = true;
   }
}

// Закрытие старого живого бара: дописываем остаток тиков, считаем coverage, кладём в хранилище.
void FinalizeLiveBar(const datetime barTime, const long finalTickVolume)
{
   int tv  = (int)finalTickVolume;
   int rem = tv - g_prevTV;
   if(rem > 0)
   {
      // Тики между последним вызовом и закрытием бара: направление как у последнего тика.
      if(CarryOnFlatTick && g_dir != 0) AddUnits((double)rem, g_dir, 1.0);
      else                              AddUnits((double)rem, 0, 0.0);
      g_realTicks += (double)rem;
      g_prevTV = tv;
   }
   double cov = (tv > 0) ? g_realTicks / (double)tv : 0.0;
   if(cov > 1.0) cov = 1.0;
   if(cov < 0.0) cov = 0.0;
   if(g_buy + g_sell > 0.0)
      StoreInsert(barTime, g_buy, g_sell, cov);
}

// Индекс бара с временем t в серийных массивах (0 = новейший); -1, если такого нет.
int FindBarIndex(const datetime &time[], const int total, const datetime t)
{
   for(int i = 0; i < total; i++)
   {
      if(time[i] == t) return(i);
      if(time[i] < t)  break;
   }
   return(-1);
}

// Перезапуск после смены бара: накопленная дельта прошлого бара лежит в GV. Закрываем её в хранилище:
// реально увиденная часть остаётся реальной, недостающие тики делим по OHLC-прокси и в coverage не считаем.
void LiveFlushStale(const datetime curBar, const int total, const datetime &time[], const double &open[],
                    const double &high[], const double &low[], const double &close[], const long &tick_volume[])
{
   if(!PersistLiveBar)
      return;
   string kbt = GvKey("bt");
   if(!GlobalVariableCheck(kbt))
      return;
   double btd = GlobalVariableGet(kbt);
   if(!MathIsValidNumber(btd) || btd <= 0.0 || (datetime)btd >= curBar)
      return;
   datetime bt = (datetime)btd;
   if(StoreFind(bt) >= 0)
      return;                                   // уже есть (другой экземпляр или прошлый запуск)
   int k = FindBarIndex(time, total, bt);
   if(k < 1)
      return;                                   // бара нет в истории
   double buy  = GvGet("buy", 0.0);
   double sell = GvGet("sell", 0.0);
   double tv0  = GvGet("tv", 0.0);
   double rt   = GvGet("rt", 0.0);
   if(!MathIsValidNumber(buy) || !MathIsValidNumber(sell) || !MathIsValidNumber(tv0) || !MathIsValidNumber(rt) ||
      buy < 0.0 || sell < 0.0 || tv0 < 0.0 || rt < 0.0)
      return;
   double tv  = (double)tick_volume[k];
   double rem = tv - tv0;
   if(rem > 0.0)
   {
      double f = ProxyBuyFraction(open[k], high[k], low[k], close[k]);
      buy  += rem * f;
      sell += rem * (1.0 - f);
   }
   if(buy + sell <= 0.0 || tv <= 0.0)
      return;
   double cov = MathMax(0.0, MathMin(1.0, rt / tv));
   StoreInsert(bt, buy, sell, cov);
}

// Данные закрытого бара i: реальная запись из хранилища либо OHLC-прокси.
void ClosedBarData(const int i, const datetime &time[], const double &open[], const double &high[],
                   const double &low[], const double &close[], const long &tick_volume[],
                   double &buy, double &sell, double &cov)
{
   int p = StoreFind(time[i]);
   if(p >= 0)
   {
      buy = g_stBuy[p];
      sell = g_stSell[p];
      cov = g_stCov[p];
      return;
   }
   double vol = (double)tick_volume[i];
   double f   = ProxyBuyFraction(open[i], high[i], low[i], close[i]);
   buy  = vol * f;
   sell = vol - buy;
   cov  = 0.0;
}

double g_scratch[];     // рабочий массив для медианы (метод MAD)

//+------------------------------------------------------------------+
//| Аномалия: порог по предыдущим AnomalyLookback барам (i+1 ...)      |
//+------------------------------------------------------------------+
double MedianOf(double &a[], const int n)
{
   ArraySort(a, n);                              // сортируются первые n элементов (быстрая сортировка вместо O(n^2))
   if(n % 2 == 1)
      return(a[n / 2]);
   return((a[n / 2 - 1] + a[n / 2]) / 2.0);
}

double AnomalyThreshold(const int i, const int total)
{
   int n     = IMax(3, AnomalyLookback);
   int first = i + 1;
   int last  = IMin(total - 1, i + n);
   int cnt   = last - first + 1;
   if(cnt < 3)
      return(0.0);

   if(AnomalyMethod == AN_STD)
   {
      double sum = 0.0, sumSq = 0.0;
      for(int j = first; j <= last; j++)
      {
         double v = MathAbs(BufDelta[j]);
         sum   += v;
         sumSq += v * v;
      }
      double avg = sum / cnt;
      double var = sumSq / cnt - avg * avg;
      if(var < 0.0) var = 0.0;
      return(avg + AnomalyK * MathSqrt(var));
   }

   // MAD: медиана + K * 1.4826 * медиана абсолютных отклонений (устойчиво к выбросам)
   if(ArraySize(g_scratch) < cnt)
      ArrayResize(g_scratch, cnt);
   for(int j = first; j <= last; j++)
      g_scratch[j - first] = MathAbs(BufDelta[j]);
   double med = MedianOf(g_scratch, cnt);
   for(int k = 0; k < cnt; k++)
      g_scratch[k] = MathAbs(g_scratch[k] - med);
   double mad = MedianOf(g_scratch, cnt);
   return(med + AnomalyK * 1.4826 * mad);
}

//+------------------------------------------------------------------+
//| CVD: границы сброса                                               |
//+------------------------------------------------------------------+
// Лежит ли час target в (h0, h1] с учётом перехода через полночь (работает и на H4/D1).
bool HourCrossed(const int h0, const int h1, const int target)
{
   if(h0 == h1)
      return(false);
   if(h0 < h1)
      return(target > h0 && target <= h1);
   return(target > h0 || target <= h1);
}

bool ShouldResetCVD(const int i, const int total, const datetime &time[])
{
   if(i >= total - 1)
      return(true);                          // самый старый загруженный бар
   if(CVDResetMode == CVD_RESET_NONE)
      return(false);
   bool newDay = ((long)time[i] / 86400 != (long)time[i + 1] / 86400);
   if(CVDResetMode == CVD_RESET_DAILY)
      return(newDay);
   int h0 = TimeHour(time[i + 1]);
   int h1 = TimeHour(time[i]);
   return(newDay || HourCrossed(h0, h1, AsiaOpenHour) || HourCrossed(h0, h1, LondonOpenHour) ||
          HourCrossed(h0, h1, NewYorkOpenHour));
}

//+------------------------------------------------------------------+
//| Заполнение всех буферов бара i по его buy/sell/coverage.          |
//| Возвращает true, если дельта бара аномальна.                       |
//+------------------------------------------------------------------+
bool FillBar(const int i, const int total, const double buy, const double sell, const double cov,
             const datetime &time[])
{
   double delta = buy - sell;
   BufDelta[i] = delta;
   BufCov[i]   = cov;

   double thr = AnomalyThreshold(i, total);
   bool   an  = (thr > 0.0 && MathAbs(delta) > thr);

   BufBull[i]   = EMPTY_VALUE;
   BufBullAn[i] = EMPTY_VALUE;
   BufBear[i]   = EMPTY_VALUE;
   BufBearAn[i] = EMPTY_VALUE;
   if(delta > 0.0)
   {
      if(an) BufBullAn[i] = delta;
      else   BufBull[i]   = delta;
   }
   else if(delta < 0.0)
   {
      if(an) BufBearAn[i] = delta;
      else   BufBear[i]   = delta;
   }

   // CVD считается всегда (дивергенция от ShowCVD не зависит)
   double prevAll = (i >= total - 1) ? 0.0 : BufCvdAll[i + 1];
   BufCvdAll[i]   = prevAll + delta;
   if(ShouldResetCVD(i, total, time))
      BufCvdBase[i] = prevAll;
   else
      BufCvdBase[i] = BufCvdBase[i + 1];
   BufCVD[i] = ShowCVD ? (BufCvdAll[i] - BufCvdBase[i]) : EMPTY_VALUE;

   BufEst[i]  = (cov < MinCoverage) ? 0.0 : EMPTY_VALUE;
   BufBuy[i]  = EMPTY_VALUE;
   BufSell[i] = EMPTY_VALUE;
   return(an);
}

//+------------------------------------------------------------------+
//| Алерты                                                            |
//+------------------------------------------------------------------+
void MaybeAlertAnomaly(const datetime barTime, const double delta)
{
   if(!EnableAnomalyAlerts || g_isHelper)
      return;
   if(g_alertAnomalyBar == barTime)
      return;
   g_alertAnomalyBar = barTime;
   Alert(IND_NAME, " ", _Symbol, " ", IntegerToString((int)_Period), ": аномальная ",
         (delta >= 0.0 ? "БЫЧЬЯ" : "МЕДВЕЖЬЯ"), " дельта ", DoubleToString(delta, 0));
}

void RaiseSignalAlert(const datetime barTime, const int dir, const string why)
{
   if(!EnableSignalAlerts || g_isHelper)
      return;
   if(g_alertSignalBar == barTime && g_alertSignalDir == dir)
      return;
   g_alertSignalBar = barTime;
   g_alertSignalDir = dir;
   Alert(IND_NAME, " ", _Symbol, " ", IntegerToString((int)_Period), ": сигнал ",
         (dir > 0 ? "BUY" : "SELL"), " (", why, ")");
}

//+------------------------------------------------------------------+
//| Фракталы (строгие, r баров с каждой стороны)                       |
//+------------------------------------------------------------------+
bool IsFractalHigh(const int p, const int r, const double &high[])
{
   for(int k = 1; k <= r; k++)
      if(high[p] <= high[p - k] || high[p] <= high[p + k])
         return(false);
   return(true);
}

bool IsFractalLow(const int p, const int r, const double &low[])
{
   for(int k = 1; k <= r; k++)
      if(low[p] >= low[p - k] || low[p] >= low[p + k])
         return(false);
   return(true);
}

// Все ли бары a..b (серийные индексы, a <= b) реальные по coverage.
bool AllReal(const int a, const int b)
{
   for(int j = a; j <= b; j++)
      if(BufCov[j] < MinCoverage)
         return(false);
   return(true);
}

//+------------------------------------------------------------------+
//| Лесенка дельты на баре j (три бара: j - новейший, j+1, j+2).      |
//| +1 (BUY):  d(j+2) < d(j+1) < d(j), старт отрицательный - дельта   |
//|            ступенчато растёт: от минуса к нулю или через ноль.    |
//| -1 (SELL): d(j+2) > d(j+1) > d(j), старт положительный - дельта   |
//|            ступенчато падает: от плюса к нулю или через ноль.     |
//| Каждый шаг не меньше DecayMinStepPct % от |дельты| старшего бара.  |
//+------------------------------------------------------------------+
int DecayLadder(const int j, const int total, const long &tick_volume[])
{
   if(j < 0 || j + 2 >= total)
      return(0);
   if(!SignalsOnEstimated && !AllReal(j, j + 2))
      return(0);
   double d0   = BufDelta[j];
   double d1   = BufDelta[j + 1];
   double d2   = BufDelta[j + 2];
   double vol2 = (double)tick_volume[j + 2];
   double a2   = MathAbs(d2);
   if(vol2 <= 0.0 || a2 / vol2 * 100.0 < DecayMinStartPct)
      return(0);
   double minStep = a2 * DecayMinStepPct / 100.0;
   double step1   = d1 - d2;
   double step2   = d0 - d1;
   if(d2 < 0.0 && step1 > 0.0 && step2 > 0.0 && step1 >= minStep && step2 >= minStep)
      return(1);
   if(d2 > 0.0 && step1 < 0.0 && step2 < 0.0 && -step1 >= minStep && -step2 >= minStep)
      return(-1);
   return(0);
}

//+------------------------------------------------------------------+
//| Стрелки сигналов на основном графике (объекты окна 0)             |
//+------------------------------------------------------------------+
// Цена одного пикселя в основном окне графика; 0.0, если график ещё не готов (размер не известен).
double ChartPricePerPixel()
{
   long   cid  = ChartID();
   double pmax = ChartGetDouble(cid, CHART_PRICE_MAX, 0);
   double pmin = ChartGetDouble(cid, CHART_PRICE_MIN, 0);
   long   h    = ChartGetInteger(cid, CHART_HEIGHT_IN_PIXELS, 0);
   if(h <= 0 || pmax <= pmin)
      return(0.0);
   return((pmax - pmin) / (double)h);
}

// Согласуется ли дельта бара i с направлением сигнала dir (>0 BUY, <0 SELL) по условию CS_DeltaMode.
// Нужна для окраски стрелок: согласованные - цветные, остальные - серые (нет реальной дельты = не согласована).
bool DeltaAgrees(const int i, const int dir)
{
   double d0 = BufDelta[i];
   double d1 = (i + 1 < ArraySize(BufDelta) ? BufDelta[i + 1] : EMPTY_VALUE);
   if(d0 == EMPTY_VALUE) d0 = 0.0;
   if(d1 == EMPTY_VALUE) d1 = 0.0;
   bool bySign   = (dir > 0 ? (d0 > 0.0) : (d0 < 0.0));
   bool byChange = (dir > 0 ? (d0 > d1)  : (d0 < d1));
   return(CS_DeltaMode == CSD_SIGN_ONLY ? bySign
                                        : (CS_DeltaMode == CSD_CHANGE_ONLY ? byChange : (bySign || byChange)));
}

string ArrowName(const datetime t, const int dir)
{
   return(OBJ_PREFIX + "S" + (dir > 0 ? "B_" : "S_") + IntegerToString((int)t));
}

string ArrowLabelName(const datetime t, const int dir)
{
   return(OBJ_PREFIX + "ST" + (dir > 0 ? "B_" : "S_") + IntegerToString((int)t));
}

void UnmarkSignals(const datetime t)
{
   if(!g_mainArrows)
      return;
   ObjectDelete(0, ArrowName(t, 1));
   ObjectDelete(0, ArrowName(t, -1));
   ObjectDelete(0, ArrowLabelName(t, 1));
   ObjectDelete(0, ArrowLabelName(t, -1));
}

// mask: 1 = A (поглощение), 2 = B (дивергенция), 4 = C (лесенка).
// Форма стрелки - по главному основанию (приоритет B > C > A); размер - базовый размер главного основания
// + 1 за каждое дополнительное совпавшее (максимум 5). Буква(ы) стоит между свечой и остриём стрелки и
// перечисляет все основания.
void MarkSignal(const int i, const int dir, const int mask, const string why, const int total,
                const datetime &time[], const double &high[], const double &low[])
{
   if(!g_mainArrows)
      return;
   int n = ((mask & 1) != 0 ? 1 : 0) + ((mask & 2) != 0 ? 1 : 0) + ((mask & 4) != 0 ? 1 : 0);
   if(n == 0)
      return;

   int codeUp = ArrowCodeA;
   int size   = ArrowSizeA;
   if((mask & 2) != 0)
   {
      codeUp = ArrowCodeB;
      size   = ArrowSizeB;
   }
   else if((mask & 4) != 0)
   {
      codeUp = ArrowCodeC;
      size   = ArrowSizeC;
   }
   size = IMin(5, size + n - 1);
   int   code = (dir > 0 ? codeUp : codeUp + 1);
   color clr  = ((GrayAbcArrows && !DeltaAgrees(i, dir)) ? GrayArrowColor : (dir > 0 ? ArrowBuyColor : ArrowSellColor));

   int    cnt = IMin(14, total - i);
   double sum = 0.0;
   for(int j = i; j < i + cnt; j++)
      sum += (high[j] - low[j]);
   double avg = (cnt > 0) ? sum / cnt : 0.0;
   double off = (avg > 0.0) ? avg * ArrowOffsetPct / 100.0 : _Point * 10.0;
   double ppx = (ArrowShowLabels ? ChartPricePerPixel() : 0.0);
   if(ppx > 0.0)
      off = MathMax(off, 14.0 * ppx);          // в зазоре между свечой и стрелкой должна поместиться буква
   double price = (dir > 0) ? low[i] - off : high[i] + off;

   string name = ArrowName(time[i], dir);
   if(!ObjectCreate(0, name, OBJ_ARROW, 0, time[i], price))
      return;
   ObjectSetInteger(0, name, OBJPROP_ARROWCODE, code);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_WIDTH, size);
   ObjectSetInteger(0, name, OBJPROP_ANCHOR, (dir > 0 ? ANCHOR_TOP : ANCHOR_BOTTOM));
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
   ObjectSetString(0, name, OBJPROP_TOOLTIP, (dir > 0 ? "BUY: " : "SELL: ") + why);

   if(!ArrowShowLabels)
      return;
   string letters = "";
   if((mask & 1) != 0) letters += "A";
   if((mask & 2) != 0) letters += "B";
   if((mask & 4) != 0) letters += "C";

   // Буква стоит в зазоре между свечой и остриём стрелки, вплотную к острию: на любом масштабе графика.
   double lp = (dir > 0) ? price + 2.0 * ppx : price - 2.0 * ppx;
   string ln = ArrowLabelName(time[i], dir);
   if(!ObjectCreate(0, ln, OBJ_TEXT, 0, time[i], lp))
      return;
   ObjectSetString(0, ln, OBJPROP_TEXT, letters);
   ObjectSetString(0, ln, OBJPROP_FONT, "Arial");
   ObjectSetInteger(0, ln, OBJPROP_FONTSIZE, 8);
   ObjectSetInteger(0, ln, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, ln, OBJPROP_ANCHOR, (dir > 0 ? ANCHOR_LOWER : ANCHOR_UPPER));   // текст растёт в сторону свечи
   ObjectSetInteger(0, ln, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, ln, OBJPROP_HIDDEN, true);
   ObjectSetString(0, ln, OBJPROP_TOOLTIP, (dir > 0 ? "BUY: " : "SELL: ") + why);
}

//+------------------------------------------------------------------+
//| Свечные сигналы Momentum / Stochastic %K, %D / MACD / CCI.        |
//| BUY : медвежья свеча, индикатор на ней выше, чем на предыдущей;   |
//| SELL: бычья свеча, индикатор на ней ниже, чем на предыдущей.      |
//| Фильтр по дельте - BufDelta этого же индикатора (бар и предыдущий)|
//+------------------------------------------------------------------+
#define CS_ATR_PERIOD  14
#define CMB_CANDLE_BITS 2040    // биты свечных оснований общего сигнала: Momentum, %K, %D, CCI1, CCI2, MACD быстрая (256), MACD медленная (512), RSI-тренд (1024)

void AddWhy(string &list, const string item)
{
   if(list != "")
      list += ", ";
   list += item;
}

string CsArrowName(const int kind, const datetime t, const int dir)
{
   return(OBJ_PREFIX + "SX" + IntegerToString(kind) + (dir > 0 ? "B_" : "S_") + IntegerToString((int)t));
}

// Удаляет все стрелки свечных сигналов (при полном пересчёте).
void CsDeleteAll()
{
   if(!g_mainArrows)
      return;
   string pfx = OBJ_PREFIX + "SX";
   long chartId = ChartID();
   for(int k = ObjectsTotal(chartId, -1, -1) - 1; k >= 0; k--)
   {
      string nm = ObjectName(chartId, k, -1, -1);
      if(StringFind(nm, pfx) == 0)
         ObjectDelete(0, nm);
   }
}

void CsPutArrow(const int kind, const datetime t, const int dir, const double price,
                const int codeUp, const color clrBuy, const color clrSell, const string tip)
{
   string name = CsArrowName(kind, t, dir);
   ObjectDelete(0, name);
   if(!ObjectCreate(0, name, OBJ_ARROW, 0, t, price))
      return;
   ObjectSetInteger(0, name, OBJPROP_ARROWCODE, (dir > 0 ? codeUp : codeUp + 1));
   ObjectSetInteger(0, name, OBJPROP_COLOR, (g_csGray ? GrayArrowColor : (dir > 0 ? clrBuy : clrSell)));
   ObjectSetInteger(0, name, OBJPROP_WIDTH, IMax(1, IMin(5, CS_ArrowSize + g_csBoost)));
   ObjectSetInteger(0, name, OBJPROP_ANCHOR, (dir > 0 ? ANCHOR_TOP : ANCHOR_BOTTOM));
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
   ObjectSetString(0, name, OBJPROP_TOOLTIP, tip);
}

void EvaluateCandleSignals(const int i, const int total, const datetime &time[], const double &open[],
                           const double &high[], const double &low[], const double &close[], const bool alertNow)
{
   //--- режим общего сигнала: считаем только отмеченные галочками основания; объекты не нужны, работает и в helper для моста
   if(CMB_Enable)
   {
      if((g_cmbSel & CMB_CANDLE_BITS) == 0)
         return;
   }
   else if(!CS_Enable || !g_mainArrows)
      return;
   if(i < 1 || i > SignalHistoryBars || i + g_csNeed >= total)
      return;
   bool uMom = (CMB_Enable ? CMB_UseMom    : CS_UseMomentum);
   bool uK   = (CMB_Enable ? CMB_UseStochK : CS_UseStoch);
   bool uD   = (CMB_Enable ? CMB_UseStochD : CS_UseStochSlow);
   bool uMF  = (CMB_Enable ? CMB_UseMacdFast : CS_UseMacdFast);
   bool uMS  = (CMB_Enable ? CMB_UseMacdSlow : CS_UseMacdSlow);
   bool uC1  = (CMB_Enable ? CMB_UseCci1   : CS_UseCci1);
   bool uC2  = (CMB_Enable ? CMB_UseCci2   : CS_UseCci2);
   bool uRT  = (CMB_Enable ? CMB_UseRsiTrend : CS_UseRsiTrend);

   bool bear = (close[i] < open[i]);       // медвежья свеча -> BUY
   bool bull = (close[i] > open[i]);       // бычья свеча -> SELL
   if(!bear && !bull)
      return;                              // доджи - сигнала нет

   //--- фильтр закрытия: свеча не должна закрыться за границей предыдущей свечи.
   //--- Остальные виды - по CS_CloseFilter, RSI-тренд - по своему переключателю RT_CloseFilter.
   if((bear && NormalizeDouble(close[i] - low[i + 1],  _Digits) < 0.0) ||
      (bull && NormalizeDouble(close[i] - high[i + 1], _Digits) > 0.0))
   {
      if(CS_CloseFilter)
      {
         uMom = false;  uK = false;  uD = false;  uMF = false;  uMS = false;  uC1 = false;  uC2 = false;
      }
      if(RT_CloseFilter)
         uRT = false;
      if(!uMom && !uK && !uD && !uMF && !uMS && !uC1 && !uC2 && !uRT)
         return;
   }

   //--- фильтр по дельте (необязательный, включается отдельно для каждого вида сигнала):
   //--- BUY - дельта положительная/растёт, SELL - отрицательная/падает (к предыдущему бару)
   bool deltaSign = false;                 // знак дельты совпал с направлением сигнала (усиление)
   if(CS_DeltaMom || CS_DeltaStochK || CS_DeltaStochD || CS_DeltaMacdFast || CS_DeltaMacdSlow ||
      CS_DeltaCci1 || CS_DeltaCci2 || CS_DeltaRsiTrend || CS_DeltaBoost)
   {
      double d0 = BufDelta[i];
      double d1 = BufDelta[i + 1];
      if(d0 == EMPTY_VALUE) d0 = 0.0;
      if(d1 == EMPTY_VALUE) d1 = 0.0;
      bool bySign   = bear ? (d0 > 0.0) : (d0 < 0.0);
      bool byChange = bear ? (d0 > d1)  : (d0 < d1);
      bool ok = (CS_DeltaMode == CSD_SIGN_ONLY ? bySign
                                               : (CS_DeltaMode == CSD_CHANGE_ONLY ? byChange : (bySign || byChange)));
      deltaSign = bySign;
      if(!ok)                              // дельта не подходит: гасим только те виды, у которых фильтр включён
      {
         if(CS_DeltaMom)    uMom = false;
         if(CS_DeltaStochK) uK   = false;
         if(CS_DeltaStochD) uD   = false;
         if(CS_DeltaMacdFast) uMF = false;
         if(CS_DeltaMacdSlow) uMS = false;
         if(CS_DeltaCci1)   uC1  = false;
         if(CS_DeltaCci2)   uC2  = false;
         if(CS_DeltaRsiTrend) uRT = false;
      }
   }
   g_csBoost = (CS_DeltaBoost && deltaSign) ? 1 : 0;

   bool momSig = false, kSig = false, dSig = false, c1Sig = false, c2Sig = false, mfSig = false, msSig = false, rtSig = false;

   if(uMom)
   {
      double m0 = iMomentum(NULL, 0, CS_MomentumPeriod, CS_AppliedPrice, i);
      double m1 = iMomentum(NULL, 0, CS_MomentumPeriod, CS_AppliedPrice, i + 1);
      if(m0 > 0.0 && m1 > 0.0)             // 0 = нет данных
         momSig = bear ? (m0 > m1) : (m0 < m1);
   }
   if(uK)
   {
      double s0 = iStochastic(NULL, 0, CS_StochK, CS_StochD, CS_StochSlowing, CS_StochMethod, CS_StochField, MODE_MAIN, i);
      double s1 = iStochastic(NULL, 0, CS_StochK, CS_StochD, CS_StochSlowing, CS_StochMethod, CS_StochField, MODE_MAIN, i + 1);
      kSig = bear ? (s0 > s1) : (s0 < s1);
   }
   if(uD)
   {
      double e0 = iStochastic(NULL, 0, CS_StochK, CS_StochD, CS_StochSlowing, CS_StochMethod, CS_StochField, MODE_SIGNAL, i);
      double e1 = iStochastic(NULL, 0, CS_StochK, CS_StochD, CS_StochSlowing, CS_StochMethod, CS_StochField, MODE_SIGNAL, i + 1);
      dSig = bear ? (e0 > e1) : (e0 < e1);
   }
   if(uMF)                                             // MACD быстрая = основная линия
   {
      double f0 = iMACD(NULL, 0, CS_MacdFast, CS_MacdSlow, CS_MacdSignal, CS_MacdPrice, MODE_MAIN, i);
      double f1 = iMACD(NULL, 0, CS_MacdFast, CS_MacdSlow, CS_MacdSignal, CS_MacdPrice, MODE_MAIN, i + 1);
      mfSig = bear ? (f0 > f1) : (f0 < f1);
   }
   if(uMS)                                             // MACD медленная = сигнальная линия
   {
      double g0 = iMACD(NULL, 0, CS_MacdFast, CS_MacdSlow, CS_MacdSignal, CS_MacdPrice, MODE_SIGNAL, i);
      double g1 = iMACD(NULL, 0, CS_MacdFast, CS_MacdSlow, CS_MacdSignal, CS_MacdPrice, MODE_SIGNAL, i + 1);
      msSig = bear ? (g0 > g1) : (g0 < g1);
   }
   if(uC1)
   {
      double a0 = iCCI(NULL, 0, CS_Cci1Period, CS_CciPrice, i);
      double a1 = iCCI(NULL, 0, CS_Cci1Period, CS_CciPrice, i + 1);
      c1Sig = bear ? (a0 > a1) : (a0 < a1);
   }
   if(uC2)
   {
      double b0 = iCCI(NULL, 0, CS_Cci2Period, CS_CciPrice, i);
      double b1 = iCCI(NULL, 0, CS_Cci2Period, CS_CciPrice, i + 1);
      c2Sig = bear ? (b0 > b1) : (b0 < b1);
   }
   if(uRT && (RT_UseRsi || RT_UseMom || RT_UseStoch))   // как в индикаторе рси_тренд (бар-фильтр: BUY на медвежьей, SELL на бычьей свече)
   {
      bool rsiOk = true, momOk = true, stOk = true;
      if(RT_UseRsi)                                    // BUY: быстрый RSI >= медленного, SELL: <=
      {
         double r1 = iRSI(NULL, 0, RT_RsiFast, PRICE_CLOSE, i);
         double r2 = iRSI(NULL, 0, RT_RsiSlow, PRICE_CLOSE, i);
         rsiOk = bear ? (r1 >= r2) : (r1 <= r2);
      }
      if(RT_UseMom)                                    // Momentum свечи против предыдущей
      {
         double q0 = iMomentum(NULL, 0, RT_MomPeriod, PRICE_CLOSE, i);
         double q1 = iMomentum(NULL, 0, RT_MomPeriod, PRICE_CLOSE, i + 1);
         momOk = (q0 > 0.0 && q1 > 0.0 && (bear ? (q0 > q1) : (q0 < q1)));   // 0 = нет данных
      }
      if(RT_UseStoch)                                  // Stochastic свечи против предыдущей (Low/High, SMA)
      {
         double t0 = iStochastic(NULL, 0, RT_StochK, RT_StochD, RT_StochSlowing, MODE_SMA, STO_LOWHIGH, (int)RT_StochLine, i);
         double t1 = iStochastic(NULL, 0, RT_StochK, RT_StochD, RT_StochSlowing, MODE_SMA, STO_LOWHIGH, (int)RT_StochLine, i + 1);
         stOk = bear ? (t0 > t1) : (t0 < t1);
      }
      rtSig = (rsiOk && momOk && stOk);
   }
   if(!momSig && !kSig && !dSig && !mfSig && !msSig && !c1Sig && !c2Sig && !rtSig)
      return;
   if(CMB_Enable)                                      // режим общего сигнала: только копим основания, стрелку рисует EvaluateCombined
   {
      int cm = (momSig ? 8 : 0) | (kSig ? 16 : 0) | (dSig ? 32 : 0) | (c1Sig ? 64 : 0) | (c2Sig ? 128 : 0) |
               (mfSig ? 256 : 0) | (msSig ? 512 : 0) | (rtSig ? 1024 : 0);
      if(bear) g_cmbBuy |= cm; else g_cmbSell |= cm;
      return;
   }

   //--- отступы в пикселях: стрелки лежат вплотную к свече и друг к другу на любом масштабе графика
   double ppx = ChartPricePerPixel();
   if(ppx <= 0.0)                                      // график ещё не готов: оцениваем по ATR (ATR ~ 30 пикселей)
   {
      double atr = iATR(NULL, 0, CS_ATR_PERIOD, i);
      ppx = (atr > 0.0 ? atr / 30.0 : _Point);
   }
   double gap  = IMax(0, CS_ArrowGapPx)  * ppx;
   double step = IMax(0, CS_ArrowStepPx) * ppx;

   //--- стрелки от свечи наружу: Momentum, Stochastic %K, %D, MACD быстрая, MACD медленная, CCI #1, CCI #2
   int    dir   = (bear ? 1 : -1);
   g_csGray = (GrayCandleArrows && !DeltaAgrees(i, dir));
   double shift = (bear ? -step : step);
   double level = (bear ? low[i] - gap : high[i] + gap);
   string pre   = (bear ? "BUY: " : "SELL: ") + (g_csBoost > 0 ? "[знак дельты усиливает] " : "") + (g_csGray ? "[дельта не согласована] " : "");
   string why   = "";

   if(momSig)
   {
      string nm = "Momentum(" + IntegerToString(CS_MomentumPeriod) + ")";
      CsPutArrow(1, time[i], dir, level, 233, clrLime, clrRed, pre + nm);
      AddWhy(why, nm);
      level += shift;
   }
   if(kSig)
   {
      CsPutArrow(2, time[i], dir, level, 241, clrDodgerBlue, clrOrange, pre + "Stochastic %K");
      AddWhy(why, "Stochastic %K");
      level += shift;
   }
   if(dSig)
   {
      CsPutArrow(3, time[i], dir, level, 217, clrBlueViolet, clrChocolate, pre + "Stochastic %D");
      AddWhy(why, "Stochastic %D");
      level += shift;
   }
   if(mfSig)
   {
      string nm = "MACD(" + IntegerToString(CS_MacdFast) + "," + IntegerToString(CS_MacdSlow) + "," + IntegerToString(CS_MacdSignal) + ") быстрая";
      CsPutArrow(6, time[i], dir, level, 241, clrSpringGreen, clrTomato, pre + nm);
      AddWhy(why, nm);
      level += shift;
   }
   if(msSig)
   {
      string nm = "MACD(" + IntegerToString(CS_MacdFast) + "," + IntegerToString(CS_MacdSlow) + "," + IntegerToString(CS_MacdSignal) + ") медленная";
      CsPutArrow(7, time[i], dir, level, 217, clrPlum, clrKhaki, pre + nm);
      AddWhy(why, nm);
      level += shift;
   }
   if(c1Sig)
   {
      string nm = "CCI(" + IntegerToString(CS_Cci1Period) + ")";
      CsPutArrow(4, time[i], dir, level, 225, clrAqua, clrMagenta, pre + nm);
      AddWhy(why, nm);
      level += shift;
   }
   if(c2Sig)
   {
      string nm = "CCI(" + IntegerToString(CS_Cci2Period) + ")";
      CsPutArrow(5, time[i], dir, level, 221, clrGold, clrHotPink, pre + nm);
      AddWhy(why, nm);
      level += shift;
   }
   if(rtSig)
   {
      CsPutArrow(8, time[i], dir, level, 233, clrYellow, clrDeepPink, pre + "RSI-тренд");
      AddWhy(why, "RSI-тренд");
   }

   if(alertNow && CS_Alerts)
      RaiseSignalAlert(time[i], dir, "свеча: " + why);
}

//+------------------------------------------------------------------+
//| Сигналы бара i: A "поглощение", B "дивергенция цена/CVD",         |
//| C "лесенка дельты" (три бара подряд).                             |
//| Бар подтверждения i; для B фрактал стоит на p = i + r.            |
//| alertNow = true: сообщить о сигнале (только для свежих баров).    |
//+------------------------------------------------------------------+
void EvaluateSignals(const int i, const int total, const datetime &time[], const double &high[],
                     const double &low[], const long &tick_volume[], const bool alertNow)
{
   if(!EnableSignals || i > SignalHistoryBars)
      return;
   UnmarkSignals(time[i]);                     // пересчёт бара: старая стрелка могла исчезнуть

   bool real = (BufCov[i] >= MinCoverage);
   bool buyA = false, sellA = false, buyB = false, sellB = false, buyC = false, sellC = false;
   bool useA = (CMB_Enable ? CMB_UseA : SigAbsorption);   // режим общего сигнала: основания выбираются галочками CMB_*
   bool useB = (CMB_Enable ? CMB_UseB : SigDivergence);
   bool useC = (CMB_Enable ? CMB_UseC : SigDecay);

   //--- A: поглощение (новый экстремум окна, дельта бара против него)
   int look = IMax(1, SignalLookback);
   if(useA && (real || SignalsOnEstimated) && i + look < total)
   {
      double vol = (double)tick_volume[i];
      double d   = BufDelta[i];
      if(vol > 0.0 && MathAbs(d) / vol * 100.0 >= SignalMinDeltaPct)
      {
         bool an = (BufBullAn[i] != EMPTY_VALUE || BufBearAn[i] != EMPTY_VALUE);
         if(!SignalNeedAnomaly || an)
         {
            if(d > 0.0)
            {
               bool newLow = true;
               for(int k = 1; k <= look; k++)
                  if(low[i] > low[i + k]) { newLow = false; break; }
               buyA = newLow;
            }
            else if(d < 0.0)
            {
               bool newHigh = true;
               for(int k = 1; k <= look; k++)
                  if(high[i] < high[i + k]) { newHigh = false; break; }
               sellA = newHigh;
            }
         }
      }
   }

   //--- B: дивергенция цена/CVD по фракталам (CVD без сброса: сброс не искажает сравнение)
   int r = IMax(1, DivergenceFractalRange);
   int p = i + r;
   if(useB && p + r < total)
   {
      int maxJ = IMin(p + IMax(r + 2, DivergenceLookbackBars), total - 1 - r);
      if(IsFractalHigh(p, r, high))
      {
         for(int j = p + 1; j <= maxJ; j++)
         {
            if(!IsFractalHigh(j, r, high))
               continue;
            if(high[p] > high[j] && (BufCvdAll[p] - BufCvdAll[j]) < 0.0 &&
               (SignalsOnEstimated || AllReal(p, j - 1)))
               sellB = true;
            break;                                     // сравниваем только с ближайшим прошлым фракталом
         }
      }
      if(IsFractalLow(p, r, low))
      {
         for(int j = p + 1; j <= maxJ; j++)
         {
            if(!IsFractalLow(j, r, low))
               continue;
            if(low[p] < low[j] && (BufCvdAll[p] - BufCvdAll[j]) > 0.0 &&
               (SignalsOnEstimated || AllReal(p, j - 1)))
               buyB = true;
            break;
         }
      }
   }

   //--- C: лесенка дельты. DecayFirstOnly: если предыдущий бар уже дал такую же лесенку, это её продолжение
   if(useC)
   {
      int c = DecayLadder(i, total, tick_volume);
      if(c != 0 && DecayFirstOnly && DecayLadder(i + 1, total, tick_volume) == c)
         c = 0;
      buyC  = (c > 0);
      sellC = (c < 0);
   }

   if(CMB_Enable)                                      // режим общего сигнала: только копим основания, решает EvaluateCombined
   {
      g_cmbBuy  |= (buyA  ? 1 : 0) | (buyB  ? 2 : 0) | (buyC  ? 4 : 0);
      g_cmbSell |= (sellA ? 1 : 0) | (sellB ? 2 : 0) | (sellC ? 4 : 0);
      return;
   }

   bool buy  = (buyA || buyB || buyC);
   bool sell = (sellA || sellB || sellC);
   if(buy && sell)
      return;                                          // противоречие: оба гасим

   string why = "";
   if(buyA || sellA) why = "поглощение";
   if(buyB || sellB) why = (why == "" ? "дивергенция CVD" : why + " + дивергенция CVD");
   if(buyC || sellC) why = (why == "" ? "лесенка дельты" : why + " + лесенка дельты");

   int maskBuy  = (buyA ? 1 : 0) | (buyB ? 2 : 0) | (buyC ? 4 : 0);
   int maskSell = (sellA ? 1 : 0) | (sellB ? 2 : 0) | (sellC ? 4 : 0);

   double y = BufDelta[i];
   if(buy)
   {
      BufBuy[i] = (y > 0.0 ? y : 1.0);                 // ненулевое значение: мост игнорирует 0
      MarkSignal(i, 1, maskBuy, why, total, time, high, low);
      if(alertNow) RaiseSignalAlert(time[i], 1, why);
   }
   else if(sell)
   {
      BufSell[i] = (y < 0.0 ? y : -1.0);
      MarkSignal(i, -1, maskSell, why, total, time, high, low);
      if(alertNow) RaiseSignalAlert(time[i], -1, why);
   }
}

//+------------------------------------------------------------------+
//| Режим "Общий сигнал". Основания A, B, C (EvaluateSignals) и свечные |
//| (EvaluateCandleSignals) копятся в g_cmbBuy / g_cmbSell (биты:      |
//| 1=A, 2=B, 4=C, 8=Mom, 16=%K, 32=%D, 64=CCI1, 128=CCI2, 256/512=MACD).|
//| Общий сигнал бара: совпали отмеченные галочками основания          |
//| (CMB_MinMatch: 0 = все, иначе не меньше N), все в одну сторону.    |
//+------------------------------------------------------------------+
int CmbMask()
{
   return((CMB_UseA ? 1 : 0) | (CMB_UseB ? 2 : 0) | (CMB_UseC ? 4 : 0) | (CMB_UseMom ? 8 : 0) |
          (CMB_UseStochK ? 16 : 0) | (CMB_UseStochD ? 32 : 0) | (CMB_UseCci1 ? 64 : 0) | (CMB_UseCci2 ? 128 : 0) |
          (CMB_UseMacdFast ? 256 : 0) | (CMB_UseMacdSlow ? 512 : 0) | (CMB_UseRsiTrend ? 1024 : 0));
}

int CmbBits(const int m)
{
   int n = 0;
   for(int b = 0; b < 11; b++)
      if((m & (1 << b)) != 0)
         n++;
   return(n);
}

string CmbWhy(const int m)
{
   string s = "";
   if((m & 1)   != 0) AddWhy(s, "поглощение");
   if((m & 2)   != 0) AddWhy(s, "дивергенция CVD");
   if((m & 4)   != 0) AddWhy(s, "лесенка дельты");
   if((m & 8)   != 0) AddWhy(s, "Momentum(" + IntegerToString(CS_MomentumPeriod) + ")");
   if((m & 16)  != 0) AddWhy(s, "Stochastic %K");
   if((m & 32)  != 0) AddWhy(s, "Stochastic %D");
   if((m & 64)  != 0) AddWhy(s, "CCI(" + IntegerToString(CS_Cci1Period) + ")");
   if((m & 128) != 0) AddWhy(s, "CCI(" + IntegerToString(CS_Cci2Period) + ")");
   if((m & 256) != 0) AddWhy(s, "MACD быстрая");
   if((m & 512) != 0) AddWhy(s, "MACD медленная");
   if((m & 1024) != 0) AddWhy(s, "RSI-тренд");
   return(s);
}

string CmbArrowName(const datetime t, const int dir)
{
   return(OBJ_PREFIX + "SC" + (dir > 0 ? "B_" : "S_") + IntegerToString((int)t));   // префикс "S": чистится в DeleteObjects
}

void MarkCombined(const int i, const int dir, const string why, const int total,
                  const datetime &time[], const double &high[], const double &low[])
{
   if(!g_mainArrows)
      return;
   int    cnt = IMin(14, total - i);
   double sum = 0.0;
   for(int j = i; j < i + cnt; j++)
      sum += (high[j] - low[j]);
   double avg   = (cnt > 0) ? sum / cnt : 0.0;
   double off   = (avg > 0.0) ? avg * ArrowOffsetPct / 100.0 : _Point * 10.0;
   double price = (dir > 0) ? low[i] - off : high[i] + off;
   color  clr   = ((GrayAbcArrows && !DeltaAgrees(i, dir)) ? GrayArrowColor : (dir > 0 ? ArrowBuyColor : ArrowSellColor));

   string name = CmbArrowName(time[i], dir);
   if(!ObjectCreate(0, name, OBJ_ARROW, 0, time[i], price))
      return;
   ObjectSetInteger(0, name, OBJPROP_ARROWCODE, (dir > 0 ? CMB_ArrowCode : CMB_ArrowCode + 1));
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_WIDTH, CMB_ArrowSize);
   ObjectSetInteger(0, name, OBJPROP_ANCHOR, (dir > 0 ? ANCHOR_TOP : ANCHOR_BOTTOM));
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
   ObjectSetString(0, name, OBJPROP_TOOLTIP, (dir > 0 ? "BUY (общий): " : "SELL (общий): ") + why);
}

void EvaluateCombined(const int i, const int total, const datetime &time[], const double &high[],
                      const double &low[], const bool alertNow)
{
   if(!CMB_Enable || !EnableSignals || i > SignalHistoryBars)
      return;
   if(g_mainArrows)
   {
      ObjectDelete(0, CmbArrowName(time[i], 1));        // пересчёт бара: старая стрелка могла исчезнуть
      ObjectDelete(0, CmbArrowName(time[i], -1));
   }
   int  need = (CMB_MinMatch > 0 ? IMin(CMB_MinMatch, g_cmbCount) : g_cmbCount);
   int  mb   = (g_cmbBuy  & g_cmbSel);
   int  ms   = (g_cmbSell & g_cmbSel);
   bool buy  = (CmbBits(mb) >= need);
   bool sell = (CmbBits(ms) >= need);
   if(buy == sell)
      return;                                           // нет общего сигнала либо противоречие: оба гасим
   string why = CmbWhy(buy ? mb : ms);
   double y   = BufDelta[i];
   if(buy)
   {
      BufBuy[i] = (y > 0.0 ? y : 1.0);                  // ненулевое значение: мост игнорирует 0
      MarkCombined(i, 1, why, total, time, high, low);
      if(alertNow) RaiseSignalAlert(time[i], 1, "общий: " + why);
   }
   else
   {
      BufSell[i] = (y < 0.0 ? y : -1.0);
      MarkCombined(i, -1, why, total, time, high, low);
      if(alertNow) RaiseSignalAlert(time[i], -1, "общий: " + why);
   }
}

//+------------------------------------------------------------------+
//| Инфопанель (две строки-лейбла в окне индикатора)                  |
//+------------------------------------------------------------------+
void PanelLabel(const string name, const int win, const int y, const string text)
{
   int found = ObjectFind(0, name);
   if(found >= 0 && found != win)
   {
      ObjectDelete(0, name);
      found = -1;
   }
   if(found < 0)
   {
      if(!ObjectCreate(0, name, OBJ_LABEL, win, 0, 0))
         return;
      ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, name, OBJPROP_XDISTANCE, 5);
      ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
      ObjectSetString(0, name, OBJPROP_FONT, "Arial");
      ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 9);
      ObjectSetInteger(0, name, OBJPROP_COLOR, clrSilver);
   }
   ObjectSetString(0, name, OBJPROP_TEXT, text);
}

void UpdateInfoPanel(const long tickVolume0, const double cov0)
{
   if(!ShowInfoPanel || g_isHelper)
      return;
   int win = WindowFind(g_shortName);
   if(win < 0)
      return;                                   // окно ещё не создано: повторим на следующем тике
   double delta = g_buy - g_sell;
   double total = g_buy + g_sell;
   double pct   = (total > 0.0) ? delta / total * 100.0 : 0.0;
   double cvd   = BufCvdAll[0] - BufCvdBase[0];
   string line1 = StringFormat("Delta %.0f (%.1f%%)   Buy %.0f   Sell %.0f   Ticks %d",
                               delta, pct, g_buy, g_sell, (int)tickVolume0);
   string line2 = StringFormat("CVD %.0f   Real %.0f%%   %s   Store %d bars",
                               cvd, cov0 * 100.0, (TickClassify == TC_BID_ASK ? "Bid+Ask" : "Bid"), g_stCount);
   PanelLabel(OBJ_PREFIX + "L1", win, 12, line1);
   PanelLabel(OBJ_PREFIX + "L2", win, 28, line2);
}

void DeleteObjects()
{
   ObjectDelete(0, OBJ_PREFIX + "L1");
   ObjectDelete(0, OBJ_PREFIX + "L2");
   if(!g_mainArrows)
      return;
   string pfx = OBJ_PREFIX + "S";
   // chart_id как long + все аргументы: голый ObjectsTotal(0) в MQL4 неоднозначен (две перегрузки)
   long chartId = ChartID();
   for(int k = ObjectsTotal(chartId, -1, -1) - 1; k >= 0; k--)
   {
      string nm = ObjectName(chartId, k, -1, -1);
      if(StringFind(nm, pfx) == 0)
         ObjectDelete(0, nm);
   }
}

//+------------------------------------------------------------------+
bool InputsValid()
{
   string bad = "";
   if(InstanceRole < 0 || InstanceRole > 1)                    bad = "InstanceRole (0 или 1)";
   else if(SingleSideWeight < 0.0 || SingleSideWeight > 1.0)   bad = "SingleSideWeight (0..1)";
   else if(PersistEveryNTicks < 1)                             bad = "PersistEveryNTicks (>=1)";
   else if(StoreMaxBars < 100)                                 bad = "StoreMaxBars (>=100)";
   else if(MinCoverage < 0.0 || MinCoverage > 1.0)             bad = "MinCoverage (0..1)";
   else if(AsiaOpenHour < 0 || AsiaOpenHour > 23 || LondonOpenHour < 0 || LondonOpenHour > 23 ||
           NewYorkOpenHour < 0 || NewYorkOpenHour > 23)        bad = "часы сессий (0..23)";
   else if(AnomalyLookback < 3 || AnomalyLookback > 1000)      bad = "AnomalyLookback (3..1000)";
   else if(AnomalyK <= 0.0)                                    bad = "AnomalyK (>0)";
   else if(SignalLookback < 1 || SignalLookback > 100)         bad = "SignalLookback (1..100)";
   else if(SignalMinDeltaPct < 0.0 || SignalMinDeltaPct > 100.0) bad = "SignalMinDeltaPct (0..100)";
   else if(DivergenceFractalRange < 1 || DivergenceFractalRange > 10) bad = "DivergenceFractalRange (1..10)";
   else if(DivergenceLookbackBars < 5)                         bad = "DivergenceLookbackBars (>=5)";
   else if(SignalHistoryBars < 10)                             bad = "SignalHistoryBars (>=10)";
   else if(ArrowOffsetPct < 0.0 || ArrowOffsetPct > 1000.0)    bad = "ArrowOffsetPct (0..1000)";
   else if(DecayMinStartPct < 0.0 || DecayMinStartPct > 100.0) bad = "DecayMinStartPct (0..100)";
   else if(DecayMinStepPct < 0.0 || DecayMinStepPct > 100.0)   bad = "DecayMinStepPct (0..100)";
   else if(ArrowCodeA < 1 || ArrowCodeA > 254 || ArrowCodeB < 1 || ArrowCodeB > 254 ||
           ArrowCodeC < 1 || ArrowCodeC > 254)                 bad = "ArrowCodeA/B/C (1..254)";
   else if(ArrowSizeA < 1 || ArrowSizeA > 5 || ArrowSizeB < 1 || ArrowSizeB > 5 ||
           ArrowSizeC < 1 || ArrowSizeC > 5)                   bad = "ArrowSizeA/B/C (1..5)";
   else if(CS_Enable && (CS_MomentumPeriod < 1 || CS_StochK < 1 || CS_StochD < 1 || CS_StochSlowing < 1 ||
                         CS_Cci1Period < 1 || CS_Cci2Period < 1 ||
                         CS_MacdFast < 1 || CS_MacdSlow < 1 || CS_MacdSignal < 1))
      bad = "периоды свечных сигналов CS_* (>=1)";
   else if((CS_UseRsiTrend || CMB_UseRsiTrend) && (RT_RsiFast < 1 || RT_RsiSlow < 1 || RT_MomPeriod < 1 ||
                                                    RT_StochK < 1 || RT_StochD < 1 || RT_StochSlowing < 1))
      bad = "периоды RSI-тренда RT_* (>=1)";
   else if(CMB_Enable && CmbMask() == 0)
      bad = "общий сигнал: отметьте хотя бы одно основание (CMB_Use*)";
   else if(CMB_MinMatch < 0 || CMB_MinMatch > 11)
      bad = "CMB_MinMatch (0..11)";
   else if(CMB_ArrowCode < 1 || CMB_ArrowCode > 254)
      bad = "CMB_ArrowCode (1..254)";
   else if(CMB_ArrowSize < 1 || CMB_ArrowSize > 5)
      bad = "CMB_ArrowSize (1..5)";
   if(bad != "")
   {
      Print(IND_NAME, ": неверный параметр ", bad);
      return(false);
   }
   return(true);
}

//+------------------------------------------------------------------+
int OnInit()
{
   if(!InputsValid())
      return(INIT_PARAMETERS_INCORRECT);

   g_isHelper = (InstanceRole == 1);
   g_mainArrows = (ArrowsOnMainChart && !g_isHelper);
   g_shortName = IND_NAME + (g_isHelper ? " [helper]" : "");
   g_csNeed = IMax(IMax(IMax(CS_MomentumPeriod, CS_ATR_PERIOD), CS_StochK + CS_StochD + CS_StochSlowing),
                   IMax(IMax(CS_Cci1Period, CS_Cci2Period), CS_MacdSlow + CS_MacdSignal)) + 2;
   if(CS_UseRsiTrend || CMB_UseRsiTrend)         // RSI-тренд: истории нужно не меньше его периодов
      g_csNeed = IMax(g_csNeed, IMax(IMax(RT_RsiFast, RT_RsiSlow), IMax(RT_MomPeriod, RT_StochK + RT_StochD + RT_StochSlowing)) + 2);
   g_cmbSel   = CmbMask();                      // режим общего сигнала
   g_cmbCount = CmbBits(g_cmbSel);

   IndicatorBuffers(TOTAL_BUFFERS);             // 8 рисуемых + 4 расчётных
   bool ok = true;
   ok = SetIndexBuffer(0,  BufBuy) && ok;
   ok = SetIndexBuffer(1,  BufSell) && ok;
   ok = SetIndexBuffer(2,  BufBull) && ok;
   ok = SetIndexBuffer(3,  BufBullAn) && ok;
   ok = SetIndexBuffer(4,  BufBear) && ok;
   ok = SetIndexBuffer(5,  BufBearAn) && ok;
   ok = SetIndexBuffer(6,  BufCVD) && ok;
   ok = SetIndexBuffer(7,  BufEst) && ok;
   ok = SetIndexBuffer(8,  BufDelta) && ok;
   ok = SetIndexBuffer(9,  BufCov) && ok;
   ok = SetIndexBuffer(10, BufCvdAll) && ok;
   ok = SetIndexBuffer(11, BufCvdBase) && ok;
   if(!ok)
   {
      Print(IND_NAME, ": SetIndexBuffer не удался, ошибка ", GetLastError());
      return(INIT_FAILED);
   }

   // При стрелках на основном графике буферы 0/1 не рисуются, но продолжают отдавать значения мосту.
   SetIndexStyle(0, g_mainArrows ? DRAW_NONE : DRAW_ARROW);   SetIndexArrow(0, 233);
   SetIndexStyle(1, g_mainArrows ? DRAW_NONE : DRAW_ARROW);   SetIndexArrow(1, 234);
   SetIndexStyle(6, ShowCVD ? DRAW_LINE : DRAW_NONE);
   SetIndexStyle(7, DRAW_ARROW);   SetIndexArrow(7, 159);
   for(int b = 0; b < 8; b++)
      SetIndexEmptyValue(b, EMPTY_VALUE);
   if(!ShowCVD)
      SetIndexLabel(6, NULL);

   IndicatorDigits(1);
   IndicatorShortName(g_shortName);

   ResetState();
   g_gvPrefix  = "ASGDF_" + SafeSymbol() + "_" + IntegerToString((int)_Period) + "_";
   g_storeFile = "ASGDelta\\" + SafeSymbol() + "_" + IntegerToString((int)_Period) + ".bin";
   ArrayResize(g_scratch, IMax(3, AnomalyLookback) + 2);
   StoreLoad();
   return(INIT_SUCCEEDED);
}

void OnDeinit(const int reason)
{
   if(g_isHelper)
      return;
   if(g_liveBar != 0)
      LiveSave();
   StoreSave();
   DeleteObjects();
}

//+------------------------------------------------------------------+
int OnCalculate(const int rates_total,
                const int prev_calculated,
                const datetime &time[],
                const double &open[],
                const double &high[],
                const double &low[],
                const double &close[],
                const long &tick_volume[],
                const long &volume[],
                const int &spread[])
{
   if(rates_total < MIN_BARS)
      return(0);

   ArraySetAsSeries(time, true);
   ArraySetAsSeries(open, true);
   ArraySetAsSeries(high, true);
   ArraySetAsSeries(low, true);
   ArraySetAsSeries(close, true);
   ArraySetAsSeries(tick_volume, true);
   ArraySetAsSeries(BufBuy, true);
   ArraySetAsSeries(BufSell, true);
   ArraySetAsSeries(BufBull, true);
   ArraySetAsSeries(BufBullAn, true);
   ArraySetAsSeries(BufBear, true);
   ArraySetAsSeries(BufBearAn, true);
   ArraySetAsSeries(BufCVD, true);
   ArraySetAsSeries(BufEst, true);
   ArraySetAsSeries(BufDelta, true);
   ArraySetAsSeries(BufCov, true);
   ArraySetAsSeries(BufCvdAll, true);
   ArraySetAsSeries(BufCvdBase, true);

   bool fullRecalc = (prev_calculated == 0 || prev_calculated > rates_total);
   int  fillFrom   = 0;                          // самый старый закрытый бар (>=1) для пересчёта; 0 = только живой
   bool newBar     = (g_liveBar != time[0]);
   bool firstCall  = (g_liveBar == 0);

   //--- 1. Новый бар: закрываем старый живой бар (дописываем остаток тиков, кладём в хранилище)
   if(newBar && !firstCall)
   {
      int k = FindBarIndex(time, rates_total, g_liveBar);
      if(k > 0)
      {
         FinalizeLiveBar(g_liveBar, tick_volume[k]);
         fillFrom = k;
      }
      else
         fullRecalc = true;                      // старого бара нет в истории: пересчитываем всё
   }
   if(fullRecalc)
   {
      fillFrom = rates_total - 1;
      CsDeleteAll();                             // свечные стрелки пересоздаются заново вместе с историей
   }
   if(firstCall)
      LiveFlushStale(time[0], rates_total, time, open, high, low, close, tick_volume);

   //--- 2. Закрытые бары: реальная запись из хранилища либо OHLC-прокси
   for(int i = fillFrom; i >= 1; i--)
   {
      double b = 0.0, s = 0.0, c = 0.0;
      ClosedBarData(i, time, open, high, low, close, tick_volume, b, s, c);
      FillBar(i, rates_total, b, s, c, time);
      bool fresh = (!fullRecalc && newBar && i == 1);   // алерт только по только что закрытому бару
      g_cmbBuy = 0;  g_cmbSell = 0;                 // основания общего сигнала этого бара
      EvaluateSignals(i, rates_total, time, high, low, tick_volume, fresh);
      EvaluateCandleSignals(i, rates_total, time, open, high, low, close, fresh);
      EvaluateCombined(i, rates_total, time, high, low, fresh);
   }

   //--- 3. Живой бар: начало / восстановление / накопление тиков
   bool restored = false;
   if(newBar)
   {
      if(firstCall)
      {
         restored  = LiveRestore(time[0]);
         g_liveBar = time[0];
         if(!restored)
            LiveColdStart(tick_volume[0], open[0], high[0], low[0], close[0]);
      }
      else
         LiveBeginBar(time[0]);
   }
   LiveProcessTicks(tick_volume[0], !restored);   // после восстановления: тики за время простоя не считаются реальными

   double cov0 = (tick_volume[0] > 0) ? MathMin(1.0, g_realTicks / (double)tick_volume[0]) : 0.0;
   bool an0 = FillBar(0, rates_total, g_buy, g_sell, cov0, time);
   if(an0 && (cov0 >= MinCoverage || SignalsOnEstimated))   // дельта OHLC-прокси не повод для алерта
      MaybeAlertAnomaly(time[0], g_buy - g_sell);
   if(SignalPreviewBar0)
   {
      g_cmbBuy = 0;  g_cmbSell = 0;
      EvaluateSignals(0, rates_total, time, high, low, tick_volume, true);
      EvaluateCombined(0, rates_total, time, high, low, true);
   }

   //--- 4. Сохранение состояния
   if(!g_isHelper && PersistLiveBar)
   {
      g_persistCounter++;
      if(newBar || g_persistCounter >= PersistEveryNTicks)
      {
         g_persistCounter = 0;
         LiveSave();
      }
   }
   if(newBar)
      StoreSave();

   UpdateInfoPanel(tick_volume[0], cov0);
   return(rates_total);
}
//+------------------------------------------------------------------+