//+------------------------------------------------------------------+
//|                                                  RSI Signals.mq4 |
//|                                                                  |
//| Стрелки при совпадении линий RSI:                                |
//|   RSI(7) ~ RSI(14), опционально RSI(3) ~ RSI(7), RSI(3) ~ RSI(14)|
//| Сигналы считаются только по закрытым свечам (бар [1] и старше),  |
//| поэтому не перерисовываются.                                     |
//| Логика контртрендовая: бычья свеча -> SELL (над High),           |
//|                        медвежья свеча -> BUY (под Low).          |
//|                                                                  |
//| v1.50: независимые каналы оповещений; оповещение привязано ко    |
//|        времени свечи (не теряется после подгрузки истории);      |
//|        защита от сбоев iRSI; детектор нового бара по времени;    |
//|        подписи с реальными периодами RSI; проверка параметров.   |
//+------------------------------------------------------------------+
#property copyright "Author"
#property link      ""
#property version   "1.50"
#property strict
#property indicator_chart_window
#property indicator_buffers 5

//--- Внешние параметры
extern int    RSI3_Period  = 3;
extern int    RSI7_Period  = 7;
extern int    RSI14_Period = 14;
extern double Tolerance    = 1.0;      // Погрешность для совпадения RSI

//--- Включение дополнительных сигналов
extern bool   Enable_RSI3_7_Signals  = false;
extern bool   Enable_RSI3_14_Signals = false;

//--- Фильтр: BUY только если RSI(7)>=RSI(14), SELL только если RSI(7)<=RSI(14)
extern bool   Enable_RSI7_14_Filter  = false;
extern double Filter_Tolerance       = 0.0;   // допуск фильтра: BUY если RSI7 >= RSI14 - допуск (SELL зеркально)
extern bool   ShowRejected           = false; // серые точки: совпадение было, но фильтр сигнал отклонил

//--- Отображение
extern color  ArrowColor         = clrWhite;
extern int    ArrowCodeBuy       = 203;    // код символа Wingdings, 1..255
extern int    ArrowCodeSell      = 203;    // код символа Wingdings, 1..255
extern int    ArrowSize          = 2;      // толщина 1..5
extern double ArrowOffsetPercent = 0.01;   // отступ стрелки, % от цены

//--- Оповещения (только по новой закрытой свече; каналы независимы)
extern bool   EnableAlerts      = true;    // окно Alert (+ звук, если задан файл)
extern bool   EnablePush        = false;
extern bool   EnableEmail       = false;
extern string AlertSoundFile    = "";      // например "alert.wav"; пусто = только окно Alert

//--- Индикаторные буферы
double BuyBuffer[];
double SellBuffer[];
double BuyBuffer_3_7[];
double SellBuffer_3_7[];
double RejectedBuffer[];

//--- Служебные переменные
datetime lastAlertBar    = 0;      // время последней закрытой свечи, уже учтённой для оповещений (0 = расчёта ещё не было)
datetime lastBarTime     = 0;      // время бара [0] при предыдущем расчёте (детектор нового бара)
int      minBars         = 0;
bool     iRsiErrorLogged = false;  // ошибку iRSI пишем в журнал один раз
string   name3           = "";     // подписи RSI с реальными периодами
string   name7           = "";
string   name14          = "";

//+------------------------------------------------------------------+
int ClampInt(const int value, const int lo, const int hi)
  {
   if(value < lo)
      return(lo);
   if(value > hi)
      return(hi);
   return(value);
  }

//+------------------------------------------------------------------+
int OnInit()
  {
   if(RSI3_Period < 1 || RSI7_Period < 1 || RSI14_Period < 1)
     {
      Print("Parameter error: RSI periods must be >= 1");
      return(INIT_PARAMETERS_INCORRECT);
     }
   if(Tolerance < 0.0 || Filter_Tolerance < 0.0 || ArrowOffsetPercent < 0.0)
     {
      Print("Parameter error: Tolerance, Filter_Tolerance and ArrowOffsetPercent must be >= 0");
      return(INIT_PARAMETERS_INCORRECT);
     }

   int width    = ClampInt(ArrowSize,     1, 5);
   int codeBuy  = ClampInt(ArrowCodeBuy,  1, 255);
   int codeSell = ClampInt(ArrowCodeSell, 1, 255);

   int maxPeriod = RSI3_Period;
   if(RSI7_Period  > maxPeriod) maxPeriod = RSI7_Period;
   if(RSI14_Period > maxPeriod) maxPeriod = RSI14_Period;
   minBars = maxPeriod + 1;

   name3  = "RSI(" + IntegerToString(RSI3_Period)  + ")";
   name7  = "RSI(" + IntegerToString(RSI7_Period)  + ")";
   name14 = "RSI(" + IntegerToString(RSI14_Period) + ")";

   if(!SetIndexBuffer(0, BuyBuffer)      ||
      !SetIndexBuffer(1, SellBuffer)     ||
      !SetIndexBuffer(2, BuyBuffer_3_7)  ||
      !SetIndexBuffer(3, SellBuffer_3_7) ||
      !SetIndexBuffer(4, RejectedBuffer))
     {
      Print("SetIndexBuffer failed, error ", GetLastError());
      return(INIT_FAILED);
     }

   SetIndexStyle(0, DRAW_ARROW, EMPTY, width, ArrowColor);
   SetIndexArrow(0, codeBuy);
   SetIndexLabel(0, "Buy");

   SetIndexStyle(1, DRAW_ARROW, EMPTY, width, ArrowColor);
   SetIndexArrow(1, codeSell);
   SetIndexLabel(1, "Sell");

   SetIndexStyle(2, DRAW_ARROW, EMPTY, width, ArrowColor);
   SetIndexArrow(2, codeBuy);
   SetIndexLabel(2, "Buy " + name3 + "&" + name7);

   SetIndexStyle(3, DRAW_ARROW, EMPTY, width, ArrowColor);
   SetIndexArrow(3, codeSell);
   SetIndexLabel(3, "Sell " + name3 + "&" + name7);

   SetIndexStyle(4, DRAW_ARROW, EMPTY, 1, clrGray);
   SetIndexArrow(4, 159);
   SetIndexLabel(4, "Rejected by filter");

   // Неиспользуемые буферы не рисуем и не показываем в окне данных
   if(!Enable_RSI3_7_Signals)
     {
      SetIndexStyle(2, DRAW_NONE);
      SetIndexStyle(3, DRAW_NONE);
      SetIndexLabel(2, NULL);
      SetIndexLabel(3, NULL);
     }
   if(!Enable_RSI7_14_Filter || !ShowRejected)
     {
      SetIndexStyle(4, DRAW_NONE);
      SetIndexLabel(4, NULL);
     }

   for(int b = 0; b < 5; b++)
     {
      SetIndexEmptyValue(b, EMPTY_VALUE);
      SetIndexDrawBegin(b, minBars);
     }

   IndicatorShortName("RSI Overlap Signals");
   IndicatorDigits(Digits);

   // Состояние сбрасываем явно: при смене параметров глобальные переменные могут сохраниться
   lastAlertBar    = 0;
   lastBarTime     = 0;
   iRsiErrorLogged = false;

   return(INIT_SUCCEEDED);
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
   // Недостаточно истории для расчёта RSI
   if(rates_total <= minBars + 2)
      return(0);

   int maxShift = rates_total - minBars - 1;   // самый старый бар с корректным RSI
   int limit;

   if(prev_calculated <= 0 || prev_calculated > rates_total)
     {
      // первый запуск или смена истории — полный пересчёт
      limit = maxShift;
      ArrayInitialize(BuyBuffer,       EMPTY_VALUE);
      ArrayInitialize(SellBuffer,      EMPTY_VALUE);
      ArrayInitialize(BuyBuffer_3_7,   EMPTY_VALUE);
      ArrayInitialize(SellBuffer_3_7,  EMPTY_VALUE);
      ArrayInitialize(RejectedBuffer,  EMPTY_VALUE);
     }
   else
     {
      limit = rates_total - prev_calculated;   // 0 — тот же бар, 1 — новый бар
      // Страховка: новый бар определяем и по времени (rates_total может не расти,
      // если количество баров в окне ограничено)
      if(limit < 1 && Time[0] != lastBarTime)
         limit = 1;
     }

   if(limit > maxShift)
      limit = maxShift;

   // Текущий (формирующийся) бар сигналов не содержит
   BuyBuffer[0]      = EMPTY_VALUE;
   SellBuffer[0]     = EMPTY_VALUE;
   BuyBuffer_3_7[0]  = EMPTY_VALUE;
   SellBuffer_3_7[0] = EMPTY_VALUE;
   RejectedBuffer[0] = EMPTY_VALUE;

   string sigType = "";   // сигнал на последней закрытой свече (i=1)
   string sigInfo = "";

   // Используем предопределённые серийные массивы Open[]/Close[]/High[]/Low[]/Time[]
   // (индексация как у iRSI: 0 = текущий бар), а не параметры OnCalculate,
   // у которых направление индексации может не совпадать.
   for(int i = limit; i >= 1 && !IsStopped(); i--)
     {
      BuyBuffer[i]      = EMPTY_VALUE;
      SellBuffer[i]     = EMPTY_VALUE;
      BuyBuffer_3_7[i]  = EMPTY_VALUE;
      SellBuffer_3_7[i] = EMPTY_VALUE;
      RejectedBuffer[i] = EMPTY_VALUE;

      ResetLastError();
      double rsi3  = iRSI(NULL, 0, RSI3_Period,  PRICE_CLOSE, i);
      double rsi7  = iRSI(NULL, 0, RSI7_Period,  PRICE_CLOSE, i);
      double rsi14 = iRSI(NULL, 0, RSI14_Period, PRICE_CLOSE, i);

      int err = GetLastError();
      if(err == ERR_HISTORY_WILL_UPDATED)
         return(0);               // история ещё подгружается — полный пересчёт на следующем тике
      if(err != 0)
        {
         if(!iRsiErrorLogged)
           {
            Print("iRSI error ", err, " on bar ", i, " - bar skipped");
            iRsiErrorLogged = true;
           }
         continue;                // данные по этому бару недоступны — сигнал не рисуем
        }

      // Защита от некорректных значений (вне диапазона 0..100, в том числе EMPTY_VALUE)
      if(rsi3  < 0.0 || rsi3  > 100.0 ||
         rsi7  < 0.0 || rsi7  > 100.0 ||
         rsi14 < 0.0 || rsi14 > 100.0)
         continue;

      bool match_3_7  = (MathAbs(rsi3 - rsi7)  <= Tolerance);
      bool match_7_14 = (MathAbs(rsi7 - rsi14) <= Tolerance);
      bool match_3_14 = (MathAbs(rsi3 - rsi14) <= Tolerance);

      bool show_3_7  = (Enable_RSI3_7_Signals  && match_3_7);
      bool show_main = (match_7_14 || (Enable_RSI3_14_Signals && match_3_14));
      if(!show_3_7 && !show_main)
         continue;

      bool isBullish = (Close[i] > Open[i]);
      bool isBearish = (Close[i] < Open[i]);
      if(!isBullish && !isBearish)
         continue;                              // доджи — без сигнала

      // Фильтр по соотношению RSI(7) и RSI(14)
      bool buyAllowed  = true;
      bool sellAllowed = true;
      if(Enable_RSI7_14_Filter)
        {
         if(rsi7 < rsi14 - Filter_Tolerance) buyAllowed  = false;
         if(rsi7 > rsi14 + Filter_Tolerance) sellAllowed = false;
        }

      bool isSell = (isBullish && sellAllowed);   // контртрендовая логика
      bool isBuy  = (isBearish && buyAllowed);
      double offset = (ArrowOffsetPercent / 100.0) * Close[i];

      if(!isSell && !isBuy)
        {
         if(ShowRejected)
            RejectedBuffer[i] = isBullish ? High[i] + offset : Low[i] - offset;
         continue;
        }

      if(show_3_7)
        {
         if(isSell) SellBuffer_3_7[i] = High[i] + offset;
         else       BuyBuffer_3_7[i]  = Low[i]  - offset;
        }
      if(show_main)
        {
         if(isSell) SellBuffer[i] = High[i] + offset;
         else       BuyBuffer[i]  = Low[i]  - offset;
        }

      if(i == 1)
        {
         sigType = isSell ? "SELL" : "BUY";
         string info = "";
         if(match_7_14)                           info += name7 + "&" + name14 + ", ";
         if(Enable_RSI3_14_Signals && match_3_14) info += name3 + "&" + name14 + ", ";
         if(show_3_7)                             info += name3 + "&" + name7  + ", ";
         if(StringLen(info) >= 2)
            info = StringSubstr(info, 0, StringLen(info) - 2);
         sigInfo = "[" + info + "] " +
                   name3  + "=" + DoubleToString(rsi3,  1) + " " +
                   name7  + "=" + DoubleToString(rsi7,  1) + " " +
                   name14 + "=" + DoubleToString(rsi14, 1);
        }
     }

   //--- Оповещение: один раз на каждую новую закрытую свечу.
   //    При первом расчёте (загрузка, смена ТФ или параметров) свечу только запоминаем — без оповещения.
   if(lastAlertBar == 0)
      lastAlertBar = Time[1];
   else if(Time[1] > lastAlertBar)
     {
      lastAlertBar = Time[1];
      if(sigType != "")
         SendSignalAlerts(sigType, sigInfo);
     }

   lastBarTime = Time[0];
   return(rates_total);
  }

//+------------------------------------------------------------------+
//| Отправка оповещений по включённым каналам (каналы независимы)    |
//+------------------------------------------------------------------+
void SendSignalAlerts(const string sigType, const string sigInfo)
  {
   if(!EnableAlerts && !EnablePush && !EnableEmail)
      return;

   string candle = (Close[1] > Open[1]) ? "bullish" : "bearish";
   string text   = "RSI Overlap " + Symbol() + " " + TFToStr(Period()) + ": " +
                   sigType + " signal on closed " + candle + " candle at " +
                   TimeToStr(Time[1], TIME_DATE | TIME_MINUTES) + " " + sigInfo;

   if(EnableAlerts)
     {
      if(AlertSoundFile != "")
         PlaySound(AlertSoundFile);
      Alert(text);
     }
   if(EnablePush && !SendNotification(text))
      Print("SendNotification failed, error ", GetLastError());
   if(EnableEmail && !SendMail("RSI Overlap " + Symbol(), text))
      Print("SendMail failed, error ", GetLastError());
  }

//+------------------------------------------------------------------+
string TFToStr(int tf)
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
   return(IntegerToString(tf));
  }
//+------------------------------------------------------------------+
