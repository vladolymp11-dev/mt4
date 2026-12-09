//+------------------------------------------------------------------+
//|                                              FakeyPattern_v6.mq4 |
//|  Паттерн "Фейки" (Fakey): ложный пробой материнской свечи        |
//|  Сигналы делятся на "по тренду" и "контртрендовые"               |
//+------------------------------------------------------------------+
#property copyright "Custom Indicator"
#property version   "6.00"
#property strict
#property indicator_chart_window
#property indicator_buffers 4
#property indicator_color1  clrLimeGreen   // BUY по тренду
#property indicator_color2  clrRed         // SELL по тренду
#property indicator_color3  clrDodgerBlue  // BUY контртренд
#property indicator_color4  clrOrange      // SELL контртренд
#property indicator_width1  2
#property indicator_width2  2
#property indicator_width3  2
#property indicator_width4  2

//--- Какие сигналы показывать
enum ENUM_SIGNAL_FILTER
  {
   SF_ALL          = 0,  // Все сигналы
   SF_TREND_ONLY   = 1,  // Только по тренду
   SF_COUNTER_ONLY = 2   // Только контртренд
  };

//--- 1. Определение тренда (делит сигналы на "по тренду" / "контртренд")
extern ENUM_TIMEFRAMES    TrendTimeframe      = PERIOD_CURRENT;  // ТФ тренда (CURRENT = рабочий ТФ)
extern int                FastEMA_Period      = 50;              // Быстрая EMA
extern int                SlowEMA_Period      = 200;             // Медленная EMA
extern double             TrendMinSepATR      = 0.25;            // Мин. расхождение EMA (в ATR), иначе боковик = "не по тренду"
extern ENUM_SIGNAL_FILTER SignalFilter        = SF_ALL;          // Какие сигналы показывать

//--- 2. Материнская свеча и структура паттерна
extern int                ATR_Period          = 14;              // Период ATR
extern double             MinMotherATRMult    = 1.0;             // Мин. размер материнской свечи (в ATR), 0 = без фильтра
extern bool               RequireMotherExtreme= false;           // Мать должна быть outside-баром или экстремумом
extern int                ExtremumLookback    = 5;               // Глубина проверки экстремума
extern int                MinInsideBars       = 1;               // Мин. внутренних баров
extern int                MaxInsideBars       = 5;               // Макс. внутренних баров
extern bool               AllowTwoBarBreak    = true;            // Разрешить 2-свечный ложный пробой
extern double             MinSweepATR         = 0.0;             // Мин. глубина выноса за границу (в ATR)

//--- 3. Качество сигнальной свечи
extern bool               FilterSignalCandle  = true;            // Включить фильтр сигнальной свечи
extern double             MinWickRatio        = 0.35;            // Мин. тень выноса для сигнала ПО ТРЕНДУ (если свеча не в цвет сигнала)
extern double             CounterMinWickRatio = 0.50;            // Мин. тень выноса для КОНТРТРЕНДОВОГО сигнала (обязательна)
extern bool               UseVolumeFilter     = false;           // Фильтр тикового объёма
extern int                VolumeAvgPeriod     = 10;              // Период среднего объёма
extern double             VolumeMult          = 1.0;             // Объём сигнала >= среднее * множитель

//--- 4. Оповещения (только на закрытой свече)
extern bool               EnablePopupAlert    = true;            // Окно Alert
extern bool               EnablePushAlert     = false;           // Push на телефон
extern bool               EnableSoundAlert    = false;           // Звук
extern string             SoundFileName       = "alert.wav";     // Файл звука

//--- 5. Визуал и производительность
extern int                MaxBarsHistory      = 2000;            // Глубина расчёта истории (баров)
extern double             ArrowOffsetATR      = 0.25;            // Отступ стрелки от свечи (в ATR)
extern bool               DrawMotherLines     = true;            // Линии High/Low материнской свечи
extern int                LineExtendBars      = 2;               // Вынос линий вправо за сигнал (баров)
extern color              MotherHighColor     = clrTomato;       // Цвет верхней границы матери
extern color              MotherLowColor      = clrDodgerBlue;   // Цвет нижней границы матери

//--- Буферы: 0 BUY по тренду, 1 SELL по тренду, 2 BUY контртренд, 3 SELL контртренд
double BullTrendBuf[];
double BearTrendBuf[];
double BullCounterBuf[];
double BearCounterBuf[];

string   ObjPrefix        = "FakeyV6_";
int      TrendTF          = 0;
datetime LastAlertBarTime = 0;

//+------------------------------------------------------------------+
//| Инициализация                                                    |
//+------------------------------------------------------------------+
int OnInit()
  {
   if(MinInsideBars < 1 || MaxInsideBars < MinInsideBars || ATR_Period < 1 ||
      FastEMA_Period < 1 || SlowEMA_Period < 1 || VolumeAvgPeriod < 1 || ExtremumLookback < 1)
     {
      Print("FakeyPattern_v6: неверные параметры (периоды >= 1, MaxInsideBars >= MinInsideBars >= 1)");
      return(INIT_PARAMETERS_INCORRECT);
     }

   IndicatorBuffers(4);

   SetIndexBuffer(0, BullTrendBuf);
   SetIndexStyle(0, DRAW_ARROW);
   SetIndexArrow(0, 233);
   SetIndexLabel(0, "BUY Fakey (trend)");

   SetIndexBuffer(1, BearTrendBuf);
   SetIndexStyle(1, DRAW_ARROW);
   SetIndexArrow(1, 234);
   SetIndexLabel(1, "SELL Fakey (trend)");

   SetIndexBuffer(2, BullCounterBuf);
   SetIndexStyle(2, DRAW_ARROW);
   SetIndexArrow(2, 241);
   SetIndexLabel(2, "BUY Fakey (counter-trend)");

   SetIndexBuffer(3, BearCounterBuf);
   SetIndexStyle(3, DRAW_ARROW);
   SetIndexArrow(3, 242);
   SetIndexLabel(3, "SELL Fakey (counter-trend)");

   for(int b = 0; b < 4; b++)
      SetIndexEmptyValue(b, EMPTY_VALUE);

   ArraySetAsSeries(BullTrendBuf,   true);
   ArraySetAsSeries(BearTrendBuf,   true);
   ArraySetAsSeries(BullCounterBuf, true);
   ArraySetAsSeries(BearCounterBuf, true);

   TrendTF = (TrendTimeframe == PERIOD_CURRENT || (int)TrendTimeframe < _Period) ? _Period : (int)TrendTimeframe;

   IndicatorShortName("FakeyPattern_v6");
   return(INIT_SUCCEEDED);
  }

//+------------------------------------------------------------------+
//| Очистка графика                                                  |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   ObjectsDeleteAll(0, ObjPrefix);
  }

//+------------------------------------------------------------------+
//| Основной расчёт. Используются предопределённые серийные массивы  |
//| Time[], High[], Low[], Open[], Close[], Volume[] (0 = текущий).  |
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
   int minBars = MathMax(SlowEMA_Period, MathMax(ATR_Period, ExtremumLookback + VolumeAvgPeriod))
                 + MaxInsideBars + 10;
   if(rates_total < minBars + 5)
      return(0);

   // История старшего ТФ для определения тренда должна быть подгружена
   if(TrendTF != _Period && iBars(NULL, TrendTF) < SlowEMA_Period + 50)
      return(0);

   bool fullRecalc = (prev_calculated == 0);
   int  limit;

   if(fullRecalc)
     {
      limit = MathMin(rates_total - minBars - 1, MaxBarsHistory);
      ObjectsDeleteAll(0, ObjPrefix);
      ArrayInitialize(BullTrendBuf,   EMPTY_VALUE);
      ArrayInitialize(BearTrendBuf,   EMPTY_VALUE);
      ArrayInitialize(BullCounterBuf, EMPTY_VALUE);
      ArrayInitialize(BearCounterBuf, EMPTY_VALUE);
     }
   else
     {
      limit = rates_total - prev_calculated;   // 1 = появился новый бар
      if(limit <= 0)
         return(rates_total);                  // тик внутри бара: ничего не меняется
      limit = MathMin(limit, rates_total - minBars - 1);
     }

   // Бар 0 формируется, сигналы только по закрытым барам (i >= 1)
   BullTrendBuf[0]   = EMPTY_VALUE;
   BearTrendBuf[0]   = EMPTY_VALUE;
   BullCounterBuf[0] = EMPTY_VALUE;
   BearCounterBuf[0] = EMPTY_VALUE;

   for(int i = limit; i >= 1; i--)
     {
      BullTrendBuf[i]   = EMPTY_VALUE;
      BearTrendBuf[i]   = EMPTY_VALUE;
      BullCounterBuf[i] = EMPTY_VALUE;
      BearCounterBuf[i] = EMPTY_VALUE;
      ProcessBar(i);
     }

   if(fullRecalc)
      LastAlertBarTime = Time[1];   // историю не озвучиваем
   else
      CheckAlert();

   return(rates_total);
  }

//+------------------------------------------------------------------+
//| Поиск паттерна с сигнальной свечой i                             |
//+------------------------------------------------------------------+
void ProcessBar(const int i)
  {
   if(TryPattern(i, 0))
      return;
   if(AllowTwoBarBreak)
      TryPattern(i, 1);
  }

//+------------------------------------------------------------------+
//| j = 0: ложный пробой одной свечой (сигнальная = пробойная)       |
//| j = 1: пробойная свеча i+1 закрылась снаружи, i вернулась внутрь |
//| Возвращает true, если структура паттерна найдена (даже если      |
//| сигнал затем отсеян фильтрами).                                  |
//+------------------------------------------------------------------+
bool TryPattern(const int i, const int j)
  {
   int first = i + j + 1;   // ближайший к сигналу внутренний бар

   // Перебор от самой дальней матери к ближней: при вложенных
   // внутренних барах мать = самая крупная свеча цепочки
   for(int k = MaxInsideBars; k >= MinInsideBars; k--)
     {
      int m = first + k;
      double mH = High[m];
      double mL = Low[m];

      if(!AllInside(first, m - 1, mH, mL))
         continue;
      if(!IsValidMother(m))
         continue;

      int dir = BreakDirection(i, j, mH, mL);
      if(dir == 0)
         continue;

      EvaluateAndMark(i, j, m, dir, mH, mL);
      return(true);
     }
   return(false);
  }

//+------------------------------------------------------------------+
//| Все бары from..to (индексы) лежат внутри диапазона [mL, mH]      |
//+------------------------------------------------------------------+
bool AllInside(const int from, const int to, const double mH, const double mL)
  {
   for(int x = from; x <= to; x++)
     {
      if(High[x] > mH || Low[x] < mL)
         return(false);
     }
   return(true);
  }

//+------------------------------------------------------------------+
//| Направление ложного пробоя: 1 = бычий, -1 = медвежий, 0 = нет    |
//+------------------------------------------------------------------+
int BreakDirection(const int i, const int j, const double mH, const double mL)
  {
   if(j == 0)
     {
      if(Low[i] < mL && High[i] <= mH && Close[i] > mL && Close[i] < mH)
         return(1);
      if(High[i] > mH && Low[i] >= mL && Close[i] < mH && Close[i] > mL)
         return(-1);
      return(0);
     }

   int b = i + 1;   // пробойная свеча, закрылась за границей
   if(Low[b] < mL && High[b] <= mH && Close[b] <= mL
      && Close[i] > mL && Close[i] < mH && High[i] <= mH)
      return(1);
   if(High[b] > mH && Low[b] >= mL && Close[b] >= mH
      && Close[i] < mH && Close[i] > mL && Low[i] >= mL)
      return(-1);
   return(0);
  }

//+------------------------------------------------------------------+
//| Классификация (тренд / контртренд), фильтры, отметка стрелкой    |
//+------------------------------------------------------------------+
void EvaluateAndMark(const int i, const int j, const int m, const int dir,
                     const double mH, const double mL)
  {
   double atr = iATR(NULL, 0, ATR_Period, i);
   if(atr <= 0.0)
      return;

   int b = i + j;   // пробойная свеча (при j=0 совпадает с i)

   // Глубина выноса за границу матери
   double sweep = (dir == 1) ? (mL - MathMin(Low[i], Low[b]))
                             : (MathMax(High[i], High[b]) - mH);
   if(sweep < MinSweepATR * atr)
      return;

   // Тренд: сигнал "по тренду", только если направление совпало с трендом.
   // Боковик (EMA сошлись) и обратный тренд = "контртренд / не по тренду".
   int  trendDir = GetTrendDir(i);
   bool isTrend  = (trendDir == dir);

   if(SignalFilter == SF_TREND_ONLY && !isTrend)
      return;
   if(SignalFilter == SF_COUNTER_ONLY && isTrend)
      return;

   if(!CheckCandle(dir, i, isTrend))
      return;
   if(!CheckVolume(i, b))
      return;

   double offset = ArrowOffsetATR * atr;
   if(dir == 1)
     {
      double p = Low[i] - offset;
      if(isTrend) BullTrendBuf[i] = p;
      else        BullCounterBuf[i] = p;
     }
   else
     {
      double p = High[i] + offset;
      if(isTrend) BearTrendBuf[i] = p;
      else        BearCounterBuf[i] = p;
     }

   DrawMother(m, i, mH, mL);
  }

//+------------------------------------------------------------------+
//| Направление тренда на баре i: 1 вверх, -1 вниз, 0 боковик        |
//| Для старшего ТФ берётся последний ЗАКРЫТЫЙ бар до сигнала        |
//| (без заглядывания в будущее).                                    |
//+------------------------------------------------------------------+
int GetTrendDir(const int i)
  {
   int shift = i;
   if(TrendTF != _Period)
     {
      shift = iBarShift(NULL, TrendTF, Time[i], false);
      if(shift < 0)
         return(0);
      shift++;
     }

   double fast = iMA(NULL, TrendTF, FastEMA_Period, 0, MODE_EMA, PRICE_CLOSE, shift);
   double slow = iMA(NULL, TrendTF, SlowEMA_Period, 0, MODE_EMA, PRICE_CLOSE, shift);
   double atr  = iATR(NULL, TrendTF, ATR_Period, shift);
   if(atr <= 0.0 || slow <= 0.0)
      return(0);

   if(MathAbs(fast - slow) < TrendMinSepATR * atr)
      return(0);

   return(fast > slow ? 1 : -1);
  }

//+------------------------------------------------------------------+
//| Валидность материнской свечи                                     |
//+------------------------------------------------------------------+
bool IsValidMother(const int m)
  {
   double atr = iATR(NULL, 0, ATR_Period, m);
   if(atr <= 0.0)
      return(false);
   if((High[m] - Low[m]) < MinMotherATRMult * atr)
      return(false);

   if(!RequireMotherExtreme)
      return(true);

   if(High[m] > High[m + 1] && Low[m] < Low[m + 1])
      return(true);   // outside-бар

   bool isHighest = true;
   bool isLowest  = true;
   for(int k = 1; k <= ExtremumLookback; k++)
     {
      if(High[m] <= High[m + k]) isHighest = false;
      if(Low[m]  >= Low[m + k])  isLowest  = false;
     }
   return(isHighest || isLowest);
  }

//+------------------------------------------------------------------+
//| Качество сигнальной свечи                                        |
//| По тренду: свеча в цвет сигнала ИЛИ достаточная тень выноса.     |
//| Контртренд: тень выноса (пин-бар) обязательна.                   |
//+------------------------------------------------------------------+
bool CheckCandle(const int dir, const int i, const bool isTrend)
  {
   if(!FilterSignalCandle)
      return(true);

   double range = High[i] - Low[i];
   if(range <= 0.0)
      return(false);

   double minWick = isTrend ? MinWickRatio : CounterMinWickRatio;

   if(dir == 1)
     {
      double lowerWick = (MathMin(Open[i], Close[i]) - Low[i]) / range;
      if(isTrend)
         return(Close[i] > Open[i] || lowerWick >= minWick);
      return(lowerWick >= minWick);
     }

   double upperWick = (High[i] - MathMax(Open[i], Close[i])) / range;
   if(isTrend)
      return(Close[i] < Open[i] || upperWick >= minWick);
   return(upperWick >= minWick);
  }

//+------------------------------------------------------------------+
//| Фильтр тикового объёма: сигнальная или пробойная свеча           |
//+------------------------------------------------------------------+
bool CheckVolume(const int i, const int b)
  {
   if(!UseVolumeFilter)
      return(true);

   double sum = 0.0;
   int    n   = 0;
   for(int x = b + 1; x <= b + VolumeAvgPeriod; x++)
     {
      sum += (double)Volume[x];
      n++;
     }
   if(n == 0)
      return(true);

   double avg = sum / n;
   double v   = MathMax((double)Volume[i], (double)Volume[b]);
   return(v >= VolumeMult * avg);
  }

//+------------------------------------------------------------------+
//| Линии High/Low материнской свечи                                 |
//+------------------------------------------------------------------+
void DrawMother(const int m, const int i, const double mH, const double mL)
  {
   if(!DrawMotherLines)
      return;

   string id     = IntegerToString((long)Time[m]) + "_" + IntegerToString((long)Time[i]);
   int    endIdx = i - LineExtendBars;
   datetime endTime = (endIdx >= 0) ? Time[endIdx]
                                    : Time[0] + (datetime)(MathAbs(endIdx) * PeriodSeconds());

   MakeLine(ObjPrefix + "H_" + id, Time[m], mH, endTime, MotherHighColor);
   MakeLine(ObjPrefix + "L_" + id, Time[m], mL, endTime, MotherLowColor);
  }

void MakeLine(const string name, const datetime t1, const double price,
              const datetime t2, const color clr)
  {
   if(ObjectFind(0, name) >= 0)
      ObjectDelete(0, name);
   if(!ObjectCreate(0, name, OBJ_TREND, 0, t1, price, t2, price))
      return;
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_WIDTH, 1);
   ObjectSetInteger(0, name, OBJPROP_STYLE, STYLE_DOT);
   ObjectSetInteger(0, name, OBJPROP_RAY_RIGHT, false);
   ObjectSetInteger(0, name, OBJPROP_BACK, true);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
  }

//+------------------------------------------------------------------+
//| Оповещение о сигнале на только что закрытой свече (бар 1)        |
//+------------------------------------------------------------------+
bool IsSet(const double v)
  {
   return(v != EMPTY_VALUE);
  }

void CheckAlert()
  {
   if(!EnablePopupAlert && !EnablePushAlert && !EnableSoundAlert)
      return;

   int  dir     = 0;
   bool isTrend = false;

   if(IsSet(BullTrendBuf[1]))        { dir =  1; isTrend = true;  }
   else if(IsSet(BearTrendBuf[1]))   { dir = -1; isTrend = true;  }
   else if(IsSet(BullCounterBuf[1])) { dir =  1; isTrend = false; }
   else if(IsSet(BearCounterBuf[1])) { dir = -1; isTrend = false; }

   if(dir == 0)
      return;
   if(Time[1] <= LastAlertBarTime)
      return;
   LastAlertBarTime = Time[1];

   string msg = StringFormat("%s [%s] Fakey %s (%s) @ %s",
                             _Symbol,
                             GetTimeframeName(_Period),
                             dir == 1 ? "BUY" : "SELL",
                             isTrend ? "with trend" : "counter-trend",
                             DoubleToString(Close[1], _Digits));

   if(EnablePopupAlert)
      Alert(msg);
   if(EnablePushAlert)
      SendNotification(msg);
   if(EnableSoundAlert)
      PlaySound(SoundFileName);
  }

//+------------------------------------------------------------------+
string GetTimeframeName(const int tf)
  {
   switch(tf)
     {
      case PERIOD_M1:  return("M1");
      case PERIOD_M5:  return("M5");
      case PERIOD_M15: return("M15");
      case PERIOD_M30: return("M30");
      case PERIOD_H1:  return("H1");
      case PERIOD_H4:  return("H4");
      case PERIOD_D1:  return("D1");
      case PERIOD_W1:  return("W1");
      case PERIOD_MN1: return("MN1");
     }
   return("TF" + IntegerToString(tf));
  }
//+------------------------------------------------------------------+
