//+------------------------------------------------------------------+
//|                                 Momentum_Stoch_Candle_Signal.mq4 |
//+------------------------------------------------------------------+
//|  Независимые сигналы по направлению свечи.                       |
//|                                                                  |
//|  Momentum(N):                                                    |
//|    BUY  : медвежья свеча (Close < Open), Momentum на ней выше,   |
//|           чем на предыдущей свече                                |
//|    SELL : бычья свеча (Close > Open), Momentum на ней ниже,      |
//|           чем на предыдущей свече                                |
//|                                                                  |
//|  Stochastic, быстрая линия %K (MODE_MAIN):                       |
//|    BUY  : медвежья свеча, %K на ней выше, чем на предыдущей      |
//|    SELL : бычья свеча, %K на ней ниже, чем на предыдущей         |
//|                                                                  |
//|  Stochastic, медленная линия %D (MODE_SIGNAL) - своя стрелка:    |
//|    BUY  : медвежья свеча, %D на ней выше, чем на предыдущей      |
//|    SELL : бычья свеча, %D на ней ниже, чем на предыдущей         |
//|                                                                  |
//|  CCI(6) и CCI(14) - два отдельных сигнала, у каждого своя стрелка|
//|    BUY  : медвежья свеча, CCI на ней выше, чем на предыдущей     |
//|    SELL : бычья свеча, CCI на ней ниже, чем на предыдущей        |
//|                                                                  |
//|  Фильтр закрытия (для всех сигналов):                            |
//|    SELL : бычья свеча закрылась не выше High предыдущей свечи    |
//|    BUY  : медвежья свеча закрылась не ниже Low предыдущей свечи  |
//+------------------------------------------------------------------+
#property version     "1.30"
#property strict
#property description "Momentum: BUY - медвежья свеча и Momentum растёт; SELL - бычья свеча и Momentum падает"
#property description "Stochastic: то же самое для быстрой линии %K (MODE_MAIN) и для медленной линии %D (MODE_SIGNAL)"
#property description "CCI(6) и CCI(14): то же самое, у каждого CCI своя стрелка"
#property description "Фильтр закрытия: SELL - Close не выше High предыдущей свечи, BUY - Close не ниже Low предыдущей свечи"

#property indicator_chart_window
#property indicator_buffers 10
#property indicator_color1  clrLime          // Momentum BUY
#property indicator_color2  clrRed           // Momentum SELL
#property indicator_color3  clrDodgerBlue    // Stochastic %K BUY
#property indicator_color4  clrOrange        // Stochastic %K SELL
#property indicator_color5  clrAqua          // CCI #1 BUY
#property indicator_color6  clrMagenta       // CCI #1 SELL
#property indicator_color7  clrGold          // CCI #2 BUY
#property indicator_color8  clrHotPink       // CCI #2 SELL
#property indicator_color9  clrBlueViolet    // Stochastic %D (медленный) BUY
#property indicator_color10 clrChocolate     // Stochastic %D (медленный) SELL
#property indicator_width1  1
#property indicator_width2  1
#property indicator_width3  1
#property indicator_width4  1
#property indicator_width5  1
#property indicator_width6  1
#property indicator_width7  1
#property indicator_width8  1
#property indicator_width9  1
#property indicator_width10 1

//--- Momentum
input bool               InpUseMomentum    = true;                 // Momentum: показывать сигналы
input int                InpMomentumPeriod = 14;                   // Momentum: период
input ENUM_APPLIED_PRICE InpAppliedPrice   = PRICE_CLOSE;          // Momentum: цена

//--- Stochastic (общие настройки для быстрой %K и медленной %D)
input bool               InpUseStoch       = true;                 // Stochastic быстрый (%K): показывать сигналы
input bool               InpUseStochSlow   = true;                 // Stochastic медленный (%D): показывать сигналы
input int                InpStochK         = 5;                    // Stochastic: период %K
input int                InpStochD         = 3;                    // Stochastic: период %D (сигнальная линия)
input int                InpStochSlowing   = 3;                    // Stochastic: замедление (1 = "чистый" fast)
input ENUM_MA_METHOD     InpStochMethod    = MODE_SMA;             // Stochastic: метод усреднения
input ENUM_STO_PRICE     InpStochField     = STO_LOWHIGH;          // Stochastic: цены (LOWHIGH = Low/High, CLOSECLOSE = Close/Close)

//--- CCI (два независимых сигнала)
input bool               InpUseCci1        = true;                 // CCI #1: показывать сигналы
input int                InpCci1Period     = 6;                    // CCI #1: период
input bool               InpUseCci2        = true;                 // CCI #2: показывать сигналы
input int                InpCci2Period     = 14;                   // CCI #2: период
input ENUM_APPLIED_PRICE InpCciPrice       = PRICE_TYPICAL;        // CCI: цена (для обоих)

//--- общие
input bool               InpCloseFilter    = true;                 // Фильтр: закрытие не за High/Low предыдущей свечи (для всех сигналов)
input bool               InpClosedBarsOnly = true;                 // Сигналы только по закрытым свечам (без перерисовки)
input int                InpMaxBars        = 5000;                 // Сколько последних свечей считать (0 = все)
input double             InpArrowGap       = 0.3;                  // Отступ стрелки от свечи (в долях ATR)
input double             InpArrowStep      = 0.5;                  // Доп. отступ каждой следующей стрелки, если сигналы совпали (в долях ATR)
input int                InpArrowSize      = 0;                    // Размер стрелок (0 = минимальный; в MT4 допустимо 1-5)

//--- алерты
input bool               InpAlertPopup     = false;                // Алерт: окно
input bool               InpAlertSound     = false;                // Алерт: звук
input string             InpSoundFile      = "alert.wav";          // Звуковой файл для алерта
input bool               InpAlertPush      = false;                // Алерт: push на телефон
input bool               InpAlertEmail     = false;                // Алерт: e-mail

#define ATR_PERIOD      14   // ATR нужен только для отступа стрелок от свечей
#define BUF_COUNT       10   // число буферов со стрелками

//--- индикаторные буферы
double MomBuyBuf[];
double MomSellBuf[];
double StBuyBuf[];       // Stochastic %K (быстрый)
double StSellBuf[];
double Cci1BuyBuf[];
double Cci1SellBuf[];
double Cci2BuyBuf[];
double Cci2SellBuf[];
double StSlBuyBuf[];     // Stochastic %D (медленный)
double StSlSellBuf[];

datetime g_lastBarTime = 0;   // свеча, на которой уже проверяли алерты

//+------------------------------------------------------------------+
//| Название таймфрейма                                              |
//+------------------------------------------------------------------+
string TfName(const int tf)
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
   return(IntegerToString(tf) + "m");
}

//+------------------------------------------------------------------+
//| Добавить название индикатора в список через запятую              |
//+------------------------------------------------------------------+
void AddName(string &list, const string item)
{
   if(list != "")
      list += ", ";
   list += item;
}

//+------------------------------------------------------------------+
//| Отправка алертов по закрытой свече                               |
//+------------------------------------------------------------------+
void SendAlerts(const bool isBuy, const bool byMom, const bool byStoch, const bool byStochSlow,
                const bool byCci1, const bool byCci2, const int shift)
{
   string what = "";
   if(byMom)       AddName(what, "Momentum(" + IntegerToString(InpMomentumPeriod) + ")");
   if(byStoch)     AddName(what, "Stochastic %K");
   if(byStochSlow) AddName(what, "Stochastic %D");
   if(byCci1)      AddName(what, "CCI(" + IntegerToString(InpCci1Period) + ")");
   if(byCci2)      AddName(what, "CCI(" + IntegerToString(InpCci2Period) + ")");

   string text = isBuy ? "BUY: медвежья свеча, " + what + " выше, чем на предыдущей"
                       : "SELL: бычья свеча, " + what + " ниже, чем на предыдущей";

   string msg = Symbol() + " " + TfName(Period()) + " | " + text +
                " | свеча " + TimeToString(Time[shift], TIME_DATE | TIME_MINUTES);

   if(InpAlertPopup) Alert(msg);
   if(InpAlertSound) PlaySound(InpSoundFile);
   if(InpAlertPush)  SendNotification(msg);
   if(InpAlertEmail) SendMail("Momentum/Stoch/CCI Candle Signal: " + Symbol(), msg);
}

//+------------------------------------------------------------------+
int OnInit()
{
   if(!InpUseMomentum && !InpUseStoch && !InpUseStochSlow && !InpUseCci1 && !InpUseCci2)
   {
      Print("Momentum_Stoch_Candle_Signal: включи хотя бы один сигнал (Momentum, Stochastic или CCI)");
      return(INIT_PARAMETERS_INCORRECT);
   }
   if(InpMomentumPeriod < 1 || InpStochK < 1 || InpStochD < 1 || InpStochSlowing < 1 ||
      InpCci1Period < 1 || InpCci2Period < 1)
   {
      Print("Momentum_Stoch_Candle_Signal: периоды должны быть >= 1");
      return(INIT_PARAMETERS_INCORRECT);
   }

   if(!SetIndexBuffer(0, MomBuyBuf)   || !SetIndexBuffer(1, MomSellBuf)   ||
      !SetIndexBuffer(2, StBuyBuf)    || !SetIndexBuffer(3, StSellBuf)    ||
      !SetIndexBuffer(4, Cci1BuyBuf)  || !SetIndexBuffer(5, Cci1SellBuf)  ||
      !SetIndexBuffer(6, Cci2BuyBuf)  || !SetIndexBuffer(7, Cci2SellBuf)  ||
      !SetIndexBuffer(8, StSlBuyBuf)  || !SetIndexBuffer(9, StSlSellBuf))
      return(INIT_FAILED);

   int arrowWidth = InpArrowSize;          // в MT4 размер стрелки 1..5, поэтому 0 = минимальный
   if(arrowWidth < 1) arrowWidth = 1;
   if(arrowWidth > 5) arrowWidth = 5;

   for(int b = 0; b < BUF_COUNT; b++)
   {
      SetIndexStyle(b, DRAW_ARROW, STYLE_SOLID, arrowWidth);   // цвет берётся из #property / вкладки "Цвета"
      SetIndexEmptyValue(b, EMPTY_VALUE);
   }
   SetIndexArrow(0, 233);                  // Momentum BUY      - стрелка вверх
   SetIndexArrow(1, 234);                  // Momentum SELL     - стрелка вниз
   SetIndexArrow(2, 241);                  // Stochastic %K BUY - стрелка вверх
   SetIndexArrow(3, 242);                  // Stochastic %K SELL- стрелка вниз
   SetIndexArrow(4, 225);                  // CCI #1 BUY        - стрелка вверх
   SetIndexArrow(5, 226);                  // CCI #1 SELL       - стрелка вниз
   SetIndexArrow(6, 221);                  // CCI #2 BUY        - стрелка вверх
   SetIndexArrow(7, 222);                  // CCI #2 SELL       - стрелка вниз
   SetIndexArrow(8, 217);                  // Stochastic %D BUY - стрелка вверх
   SetIndexArrow(9, 218);                  // Stochastic %D SELL- стрелка вниз
   SetIndexLabel(0, "Momentum BUY");
   SetIndexLabel(1, "Momentum SELL");
   SetIndexLabel(2, "Stoch %K BUY");
   SetIndexLabel(3, "Stoch %K SELL");
   SetIndexLabel(4, "CCI(" + IntegerToString(InpCci1Period) + ") BUY");
   SetIndexLabel(5, "CCI(" + IntegerToString(InpCci1Period) + ") SELL");
   SetIndexLabel(6, "CCI(" + IntegerToString(InpCci2Period) + ") BUY");
   SetIndexLabel(7, "CCI(" + IntegerToString(InpCci2Period) + ") SELL");
   SetIndexLabel(8, "Stoch %D BUY");
   SetIndexLabel(9, "Stoch %D SELL");

   string parts = "";
   if(InpUseMomentum)  AddName(parts, "Mom " + IntegerToString(InpMomentumPeriod));
   if(InpUseStoch)     AddName(parts, "Stoch %K " + IntegerToString(InpStochK) + "," + IntegerToString(InpStochSlowing));
   if(InpUseStochSlow) AddName(parts, "Stoch %D " + IntegerToString(InpStochK) + "," + IntegerToString(InpStochD) + "," + IntegerToString(InpStochSlowing));
   if(InpUseCci1)      AddName(parts, "CCI " + IntegerToString(InpCci1Period));
   if(InpUseCci2)      AddName(parts, "CCI " + IntegerToString(InpCci2Period));
   IndicatorShortName("Candle Signals (" + parts + ")");

   g_lastBarTime = 0;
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
   //--- сколько баров нужно "позади" каждого бара (с запасом)
   int need = (int)MathMax(MathMax(MathMax(InpMomentumPeriod, ATR_PERIOD),
                                   InpStochK + InpStochD + InpStochSlowing),
                           MathMax(InpCci1Period, InpCci2Period)) + 2;
   if(rates_total < need + 1)
      return(0);

   int oldest = rates_total - need;       // самый старый бар, который можно посчитать
   int fromBar;

   if(prev_calculated <= 0 || prev_calculated > rates_total)
   {
      //--- полный пересчёт
      fromBar = oldest;
      if(InpMaxBars > 0 && fromBar > InpMaxBars - 1)
         fromBar = InpMaxBars - 1;
      ArrayInitialize(MomBuyBuf,   EMPTY_VALUE);
      ArrayInitialize(MomSellBuf,  EMPTY_VALUE);
      ArrayInitialize(StBuyBuf,    EMPTY_VALUE);
      ArrayInitialize(StSellBuf,   EMPTY_VALUE);
      ArrayInitialize(Cci1BuyBuf,  EMPTY_VALUE);
      ArrayInitialize(Cci1SellBuf, EMPTY_VALUE);
      ArrayInitialize(Cci2BuyBuf,  EMPTY_VALUE);
      ArrayInitialize(Cci2SellBuf, EMPTY_VALUE);
      ArrayInitialize(StSlBuyBuf,  EMPTY_VALUE);
      ArrayInitialize(StSlSellBuf, EMPTY_VALUE);
   }
   else
   {
      //--- 0 = тик на той же свече, 1 = открылась новая свеча
      fromBar = rates_total - prev_calculated;
      if(fromBar > oldest)
         fromBar = oldest;
   }

   int toBar = InpClosedBarsOnly ? 1 : 0;   // формирующуюся свечу пропускаем

   for(int i = fromBar; i >= toBar; i--)
   {
      MomBuyBuf[i]   = EMPTY_VALUE;
      MomSellBuf[i]  = EMPTY_VALUE;
      StBuyBuf[i]    = EMPTY_VALUE;
      StSellBuf[i]   = EMPTY_VALUE;
      Cci1BuyBuf[i]  = EMPTY_VALUE;
      Cci1SellBuf[i] = EMPTY_VALUE;
      Cci2BuyBuf[i]  = EMPTY_VALUE;
      Cci2SellBuf[i] = EMPTY_VALUE;
      StSlBuyBuf[i]  = EMPTY_VALUE;
      StSlSellBuf[i] = EMPTY_VALUE;

      bool bear = (Close[i] < Open[i]);    // медвежья свеча
      bool bull = (Close[i] > Open[i]);    // бычья свеча
      if(!bear && !bull)
         continue;                         // доджи - сигнала нет

      //--- фильтр закрытия: свеча не должна закрыться за границей предыдущей свечи
      //--- (одинаково для сигналов Momentum, Stochastic и CCI)
      if(InpCloseFilter)
      {
         if(bear && NormalizeDouble(Close[i] - Low[i + 1],  Digits) < 0.0) continue;   // BUY: закрылась ниже Low предыдущей свечи
         if(bull && NormalizeDouble(Close[i] - High[i + 1], Digits) > 0.0) continue;   // SELL: закрылась выше High предыдущей свечи
      }

      bool momUp = false, momDown = false; // Momentum выше / ниже, чем на предыдущей свече
      bool stUp  = false, stDown  = false; // %K выше / ниже, чем на предыдущей свече
      bool slUp  = false, slDown  = false; // %D выше / ниже, чем на предыдущей свече
      bool c1Up  = false, c1Down  = false; // CCI #1 выше / ниже, чем на предыдущей свече
      bool c2Up  = false, c2Down  = false; // CCI #2 выше / ниже, чем на предыдущей свече

      if(InpUseMomentum)
      {
         double m0 = iMomentum(NULL, 0, InpMomentumPeriod, InpAppliedPrice, i);
         double m1 = iMomentum(NULL, 0, InpMomentumPeriod, InpAppliedPrice, i + 1);
         if(m0 > 0.0 && m1 > 0.0)          // 0 = нет данных
         {
            momUp   = (m0 > m1);
            momDown = (m0 < m1);
         }
      }

      if(InpUseStoch)
      {
         double s0 = iStochastic(NULL, 0, InpStochK, InpStochD, InpStochSlowing,
                                 InpStochMethod, InpStochField, MODE_MAIN, i);
         double s1 = iStochastic(NULL, 0, InpStochK, InpStochD, InpStochSlowing,
                                 InpStochMethod, InpStochField, MODE_MAIN, i + 1);
         stUp   = (s0 > s1);
         stDown = (s0 < s1);
      }

      if(InpUseStochSlow)
      {
         double d0 = iStochastic(NULL, 0, InpStochK, InpStochD, InpStochSlowing,
                                 InpStochMethod, InpStochField, MODE_SIGNAL, i);
         double d1 = iStochastic(NULL, 0, InpStochK, InpStochD, InpStochSlowing,
                                 InpStochMethod, InpStochField, MODE_SIGNAL, i + 1);
         slUp   = (d0 > d1);
         slDown = (d0 < d1);
      }

      if(InpUseCci1)
      {
         double a0 = iCCI(NULL, 0, InpCci1Period, InpCciPrice, i);
         double a1 = iCCI(NULL, 0, InpCci1Period, InpCciPrice, i + 1);
         c1Up   = (a0 > a1);
         c1Down = (a0 < a1);
      }

      if(InpUseCci2)
      {
         double b0 = iCCI(NULL, 0, InpCci2Period, InpCciPrice, i);
         double b1 = iCCI(NULL, 0, InpCci2Period, InpCciPrice, i + 1);
         c2Up   = (b0 > b1);
         c2Down = (b0 < b1);
      }

      //--- BUY: медвежья свеча + рост;  SELL: бычья свеча + падение
      bool momSig = bear ? momUp : momDown;
      bool stSig  = bear ? stUp  : stDown;
      bool slSig  = bear ? slUp  : slDown;
      bool c1Sig  = bear ? c1Up  : c1Down;
      bool c2Sig  = bear ? c2Up  : c2Down;
      if(!momSig && !stSig && !slSig && !c1Sig && !c2Sig)
         continue;

      double gap = 0.0, step = 0.0;
      if(InpArrowGap > 0.0 || InpArrowStep > 0.0)
      {
         double atr = iATR(NULL, 0, ATR_PERIOD, i);
         if(InpArrowGap  > 0.0) gap  = atr * InpArrowGap;
         if(InpArrowStep > 0.0) step = atr * InpArrowStep;
      }

      if(bear)
      {
         //--- BUY: стрелки под свечой; ближе к свече Momentum, дальше Stochastic %K, %D, затем CCI #1 и CCI #2
         double level = Low[i] - gap;
         if(momSig) { MomBuyBuf[i]  = level; level -= step; }
         if(stSig)  { StBuyBuf[i]   = level; level -= step; }
         if(slSig)  { StSlBuyBuf[i] = level; level -= step; }
         if(c1Sig)  { Cci1BuyBuf[i] = level; level -= step; }
         if(c2Sig)    Cci2BuyBuf[i] = level;
      }
      else
      {
         //--- SELL: стрелки над свечой, в том же порядке
         double level = High[i] + gap;
         if(momSig) { MomSellBuf[i]  = level; level += step; }
         if(stSig)  { StSellBuf[i]   = level; level += step; }
         if(slSig)  { StSlSellBuf[i] = level; level += step; }
         if(c1Sig)  { Cci1SellBuf[i] = level; level += step; }
         if(c2Sig)    Cci2SellBuf[i] = level;
      }
   }

   if(InpClosedBarsOnly)
   {
      MomBuyBuf[0]   = EMPTY_VALUE;
      MomSellBuf[0]  = EMPTY_VALUE;
      StBuyBuf[0]    = EMPTY_VALUE;
      StSellBuf[0]   = EMPTY_VALUE;
      Cci1BuyBuf[0]  = EMPTY_VALUE;
      Cci1SellBuf[0] = EMPTY_VALUE;
      Cci2BuyBuf[0]  = EMPTY_VALUE;
      Cci2SellBuf[0] = EMPTY_VALUE;
      StSlBuyBuf[0]  = EMPTY_VALUE;
      StSlSellBuf[0] = EMPTY_VALUE;
   }

   //--- алерты: когда открывается новая свеча, проверяем только что закрытую (бар 1)
   if(InpAlertPopup || InpAlertSound || InpAlertPush || InpAlertEmail)
   {
      if(g_lastBarTime == 0)
         g_lastBarTime = Time[0];             // при запуске по истории не алертим
      else if(Time[0] != g_lastBarTime)
      {
         g_lastBarTime = Time[0];

         bool mBuy   = (MomBuyBuf[1]   != EMPTY_VALUE);
         bool sBuy   = (StBuyBuf[1]    != EMPTY_VALUE);
         bool slBuy  = (StSlBuyBuf[1]  != EMPTY_VALUE);
         bool c1Buy  = (Cci1BuyBuf[1]  != EMPTY_VALUE);
         bool c2Buy  = (Cci2BuyBuf[1]  != EMPTY_VALUE);
         bool mSell  = (MomSellBuf[1]  != EMPTY_VALUE);
         bool sSell  = (StSellBuf[1]   != EMPTY_VALUE);
         bool slSell = (StSlSellBuf[1] != EMPTY_VALUE);
         bool c1Sell = (Cci1SellBuf[1] != EMPTY_VALUE);
         bool c2Sell = (Cci2SellBuf[1] != EMPTY_VALUE);

         if(mBuy || sBuy || slBuy || c1Buy || c2Buy)
            SendAlerts(true,  mBuy,  sBuy,  slBuy,  c1Buy,  c2Buy,  1);
         else if(mSell || sSell || slSell || c1Sell || c2Sell)
            SendAlerts(false, mSell, sSell, slSell, c1Sell, c2Sell, 1);
      }
   }

   return(rates_total);
}
//+------------------------------------------------------------------+