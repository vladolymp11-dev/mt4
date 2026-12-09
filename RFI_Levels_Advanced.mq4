//+------------------------------------------------------------------+
//|                                          RFI_Levels_Advanced.mq4 |
//|      RFI LEVELS - ADVANCED REVERSAL AND IMPULSE ZONE ENGINE      |
//|                                                                  |
//|  Independent research implementation. It is not the algorithm of  |
//|  any commercial product. Ordinary MetaTrader data contain no     |
//|  order-flow information; volume features use tick volume unless  |
//|  the broker supplies real volume. See the accompanying reports.  |
//+------------------------------------------------------------------+
#property copyright "RFI Levels Advanced - independent research implementation"
#property version   "1.21"
#property description "Reversal-impulse zones with lifecycle tracking."
#property description "A research tool. Not financial advice."
#property strict
#property indicator_chart_window
#property indicator_buffers 12

#include <RFI\RFI_DataFeed.mqh>
#include <RFI\RFI_MTF.mqh>
#include <RFI\RFI_Log.mqh>
#include <RFI\RFI_Alerts.mqh>
#include <RFI\RFI_Render.mqh>

#define RFI_MIN_CHART_BARS 120

//--- general
sinput string          InpHdrGeneral="========== General ==========";   // General
input ENUM_RFI_PRESET  InpPreset=RFI_PRESET_CUSTOM;     // Preset (overrides strictness inputs)
input int              InpHistoryBars=3000;             // History bars per timeframe
input string           InpObjectPrefix="RFIA";          // Object prefix (unique per instance)
input int              InpLogLevel=1;                   // Log level (0 errors, 1 info, 2 debug)
input bool             InpJournal=false;                // Write CSV journal to MQL4\Files\RFI

//--- detection (calculation)
sinput string          InpHdrDetect="========== Detection ==========";  // Detection
input int              InpSigmaPeriod=100;              // Volatility window, bars
input bool             InpSessionAdjust=true;           // Time-of-day volatility adjustment
input int              InpExtremeLookback=10;           // Extreme lookback, bars
input double           InpPreLegSigma=3.0;              // Minimum prior leg, volatility units
input double           InpShoulderSigma=1.0;            // Shoulder threshold, volatility units
input double           InpDisplacementSigma=2.5;        // Displacement to confirm, vol. units
input int              InpMaxConfirmBars=12;            // Max bars from extreme to confirmation
input double           InpMinEfficiency=0.35;           // Minimum path efficiency (0..1)
input ENUM_RFI_STRUCT_MODE InpStructureMode=RFI_STRUCT_LOCAL; // Structure requirement
input double           InpSwingSigma=2.0;               // Swing reversal threshold, vol. units
input double           InpSpikeSigma=4.0;               // Spike guard, bar range in vol. units
input double           InpMinScore=0.0;                 // Minimum score to confirm (0..100)
input ENUM_RFI_ZONE_MODEL InpZoneModel=RFI_ZONE_ORIGIN; // Zone boundary model
input ENUM_RFI_KERNEL  InpAllocation=RFI_KERNEL_PATH;   // Volume allocation inside bars
input double           InpBaseBandSigma=1.0;            // Base band, volatility units
input double           InpValueAreaPercent=70.0;        // Value area, percent
input double           InpMinZoneSigma=0.25;            // Minimum zone width, vol. units
input double           InpMaxZoneSigma=1.5;             // Maximum zone width, vol. units
input bool             InpUseIntrabar=false;            // Refine profile with lower-TF bars
input ENUM_TIMEFRAMES  InpIntrabarTF=PERIOD_M1;         // Lower timeframe for the profile
sinput string          InpHdrWeights="---- score weights ----";         // Score weights
input double           InpWeightActivity=15.0;          // Weight: volume activity
input double           InpWeightAbsorption=5.0;         // Weight: effort versus result
input double           InpWeightConcentration=15.0;     // Weight: concentration
input double           InpWeightRejection=15.0;         // Weight: rejection
input double           InpWeightImpulse=20.0;           // Weight: impulse
input double           InpWeightStructure=15.0;         // Weight: structure
input double           InpWeightExhaustion=5.0;         // Weight: prior-leg exhaustion
input double           InpWeightHigherTF=10.0;          // Weight: higher-timeframe context

//--- volume (calculation)
sinput string          InpHdrVolume="========== Volume ==========";     // Volume
input ENUM_RFI_VOLUME_SOURCE InpVolumeSource=RFI_VOLSRC_AUTO; // Volume source
input int              InpSeasonDays=20;                // Time-of-day normalisation, days
input bool             InpRequireActivity=true;         // Require elevated activity (volume modes)
input double           InpMinVolumeZ=1.0;               // Minimum robust volume z-score
input double           InpMinRelVolume=1.25;            // Minimum relative volume
input double           InpPriceModeFactor=1.2;          // Stricter displacement without volume

//--- lifecycle (calculation)
sinput string          InpHdrLife="========== Lifecycle ==========";    // Lifecycle
input double           InpRetestArmSigma=0.5;           // Distance that arms the next test
input double           InpReactionSigma=1.0;            // Reaction distance
input int              InpAcceptCloses=2;               // Closes beyond for a break
input double           InpBreakSigma=0.75;              // Depth of those closes for a break
input double           InpDecisiveSigma=1.5;            // Single decisive close for a break
input int              InpGrindCloses=5;                // Shallow closes that invalidate
input int              InpMaxTouches=4;                 // Touches that consume a zone
input int              InpMirrorBars=100;               // Bars to confirm a role reversal
input int              InpMaxAgeBars=500;               // Maximum zone age, bars

//--- patterns (reporting only; never change zones)
sinput string          InpHdrPatterns="========== Patterns ==========";  // Patterns
input bool             InpDetectRetest=true;            // Report retests
input bool             InpTrackFirstTouch=true;         // Mark the first retest separately
input bool             InpDetectBroken=true;            // Report broken levels
input bool             InpDetectMirrored=true;          // Report mirrored levels

//--- multi-timeframe
sinput string          InpHdrMtf="========== Multi-timeframe ==========";  // Multi-timeframe
input bool             InpUseMTF=true;                  // Use higher-timeframe context
input ENUM_TIMEFRAMES  InpPrimaryTF=PERIOD_H4;          // Primary timeframe
input ENUM_TIMEFRAMES  InpSecondaryTF=PERIOD_H1;        // Secondary timeframe
input bool             InpShowPrimary=true;             // Primary-TF button on at start
input bool             InpShowSecondary=true;           // Secondary-TF button on at start
input bool             InpUseLowerConfirm=true;         // Lower-TF confirmation of retests
input ENUM_TIMEFRAMES  InpLowerTF=PERIOD_M5;            // Lower timeframe
input int              InpLowerHistoryBars=3000;        // Lower-TF history bars
input int              InpLtfWindowBars=6;              // Confirmation window, zone-TF bars

//--- visual only
sinput string          InpHdrVisual="========== Visual ==========";      // Visual
input bool             InpShowZones=true;               // Show zones
input bool             InpShowForming=true;             // Show forming (provisional) zones
input bool             InpShowOrigin=true;              // Dotted outline of the formation period
input bool             InpShowShoulder=false;           // Show shoulder area
input bool             InpShowHistory=true;             // Show ended zones
input int              InpMaxZones=25;                  // Maximum zones drawn per timeframe
input bool             InpShowCentre=true;              // Show centre line
input bool             InpShowLabels=true;              // Show labels
input bool             InpShowScore=true;               // Score in labels
input bool             InpShowPrices=false;             // Price tags
input bool             InpShowLinks=false;              // Link zones of one structural leg
input bool             InpShowMarkers=true;             // BRK / MIR / T1 markers
input color            InpBuyColor=clrDodgerBlue;       // Buy zone colour
input color            InpSellColor=clrTomato;          // Sell zone colour
input color            InpBrokenColor=clrGray;          // Broken zone colour
input color            InpTextColor=clrSilver;          // Label colour
input int              InpTransparency=75;              // Fill transparency 0..100
input ENUM_LINE_STYLE  InpBorderStyle=STYLE_SOLID;      // Border style (width 1)
input int              InpBorderWidth=1;                // Border width
input int              InpExtendBars=10;                // Extend living zones, bars

//--- dashboard
sinput string          InpHdrPanel="========== Dashboard ==========";   // Dashboard
input bool             InpShowDashboard=true;           // Dashboard (key H hides, D hides zones)
input ENUM_BASE_CORNER InpPanelCorner=CORNER_LEFT_UPPER; // Corner
input int              InpPanelX=8;                     // Horizontal offset
input int              InpPanelY=18;                    // Vertical offset
input int              InpPanelFont=8;                  // Font size
input color            InpPanelTextColor=clrWhite;      // Text colour
input color            InpPanelBackColor=C'24,28,38';   // Background colour
input color            InpPanelWarnColor=clrOrange;     // Warning colour

//--- alerts
sinput string          InpHdrAlerts="========== Alerts ==========";     // Alerts
input bool             InpAlertNewZone=true;            // New zone
input bool             InpAlertFirstRetest=true;        // First retest
input bool             InpAlertRetest=false;            // Later retests
input bool             InpAlertBroken=true;             // Broken
input bool             InpAlertMirrored=true;           // Mirrored
input bool             InpAlertInvalidated=false;       // Invalidated
input bool             InpAlertLtfConfirm=false;        // Lower-TF confirmation
input bool             InpAlertHigherTF=true;           // Include higher timeframes
input bool             InpAlertPopup=true;              // Pop-up window
input bool             InpAlertPush=false;              // Push notification
input bool             InpAlertEmail=false;             // E-mail
input bool             InpAlertSound=false;             // Sound (when pop-up is off)
input string           InpAlertSoundFile="alert.wav";   // Sound file

//--- buffers (shift 0 stays empty: only closed bars are evaluated)
double BufBuyArrow[];
double BufSellArrow[];
double BufBuyEvents[];
double BufSellEvents[];
double BufSupportTop[];
double BufSupportBottom[];
double BufResistBottom[];
double BufResistTop[];
double BufNewScore[];
double BufNewUpper[];
double BufNewLower[];
double BufMode[];

RfiMtf     g_mtf;
RfiRender  g_render;
RfiAlerts  g_alerts;
RfiJournal g_journal;
RfiFlags   g_flags;
string     g_notes[];
bool       g_started=false;
bool       g_dirty=true;
int        g_writtenBuild=-1;
int        g_written=0;
datetime   g_lastWaitDraw=0;
color      g_background=clrNONE;
int        g_calcBars=0;          // chart history seen by the last OnCalculate
datetime   g_calcTime=0;          // open time of its newest bar

//+------------------------------------------------------------------+
void ReadParameters(RfiParams &p)
  {
   RfiDefaultParams(p);
   p.sigmaPeriod=InpSigmaPeriod;
   p.sessionAdjust=InpSessionAdjust;
   p.seasonDays=InpSeasonDays;
   p.extremeLookback=InpExtremeLookback;
   p.preLegSigma=InpPreLegSigma;
   p.shoulderSigma=InpShoulderSigma;
   p.displacementSigma=InpDisplacementSigma;
   p.maxConfirmBars=InpMaxConfirmBars;
   p.minEfficiency=InpMinEfficiency;
   p.structureMode=(int)InpStructureMode;
   p.swingSigma=InpSwingSigma;
   p.spikeSigma=InpSpikeSigma;
   p.minScore=InpMinScore;
   p.zoneModel=(int)InpZoneModel;
   p.kernel=(int)InpAllocation;
   p.baseBandSigma=InpBaseBandSigma;
   p.valueAreaPercent=InpValueAreaPercent;
   p.minZoneSigma=InpMinZoneSigma;
   p.maxZoneSigma=InpMaxZoneSigma;
   p.useIntrabar=InpUseIntrabar;
   p.intrabarTf=(int)InpIntrabarTF;
   if(p.intrabarTf<=0)
      p.intrabarTf=PERIOD_M1;
   p.volumeSource=(int)InpVolumeSource;
   p.requireActivity=InpRequireActivity;
   p.minVolumeZ=InpMinVolumeZ;
   p.minRelVolume=InpMinRelVolume;
   p.priceModeFactor=InpPriceModeFactor;
   p.wActivity=InpWeightActivity;
   p.wAbsorption=InpWeightAbsorption;
   p.wConcentration=InpWeightConcentration;
   p.wRejection=InpWeightRejection;
   p.wImpulse=InpWeightImpulse;
   p.wStructure=InpWeightStructure;
   p.wExhaustion=InpWeightExhaustion;
   p.wHigherTf=InpWeightHigherTF;
   p.armSigma=InpRetestArmSigma;
   p.reactionSigma=InpReactionSigma;
   p.acceptCloses=InpAcceptCloses;
   p.breakSigma=InpBreakSigma;
   p.decisiveSigma=InpDecisiveSigma;
   p.grindCloses=InpGrindCloses;
   p.maxTouches=InpMaxTouches;
   p.mirrorBars=InpMirrorBars;
   p.maxAgeBars=InpMaxAgeBars;
  }
//+------------------------------------------------------------------+
void ReadStyle(RfiStyle &s)
  {
   s.showZones=InpShowZones;
   s.showForming=InpShowForming;
   s.showOrigin=InpShowOrigin;
   s.showShoulder=InpShowShoulder;
   s.showHistory=InpShowHistory;
   s.maxZones=InpMaxZones;
   s.showCentre=InpShowCentre;
   s.showLabels=InpShowLabels;
   s.showScore=InpShowScore;
   s.showPrices=InpShowPrices;
   s.showLinks=InpShowLinks;
   s.showMarkers=InpShowMarkers;
   s.showPrimary=InpShowPrimary;
   s.showSecondary=InpShowSecondary;
   s.buyColor=InpBuyColor;
   s.sellColor=InpSellColor;
   s.brokenColor=InpBrokenColor;
   s.textColor=InpTextColor;
   s.transparency=InpTransparency;
   s.borderStyle=(int)InpBorderStyle;
   s.borderWidth=InpBorderWidth;
   s.extendBars=InpExtendBars;
   s.showPanel=InpShowDashboard;
   s.panelCorner=(int)InpPanelCorner;
   s.panelX=InpPanelX;
   s.panelY=InpPanelY;
   s.fontSize=InpPanelFont;
   s.panelText=InpPanelTextColor;
   s.panelBack=InpPanelBackColor;
   s.panelWarn=InpPanelWarnColor;
  }
//+------------------------------------------------------------------+
void ReadAlerts(RfiAlertSettings &a)
  {
   a.popup=InpAlertPopup;
   a.push=InpAlertPush;
   a.email=InpAlertEmail;
   a.sound=InpAlertSound;
   a.soundFile=InpAlertSoundFile;
   a.onNew=InpAlertNewZone;
   a.onFirstRetest=InpAlertFirstRetest;
   a.onRetest=InpAlertRetest;
   a.onBroken=InpAlertBroken;
   a.onMirrored=InpAlertMirrored;
   a.onInvalidated=InpAlertInvalidated;
   a.onLtf=InpAlertLtfConfirm;
   a.onHigherTf=InpAlertHigherTF;
  }
//+------------------------------------------------------------------+
void AddNote(const string text)
  {
   int n=ArraySize(g_notes);
   ArrayResize(g_notes,n+1,4);
   g_notes[n]=text;
  }
//+------------------------------------------------------------------+
//| Timeframes with a show/hide button, ascending: M5, M15, M30, H1  |
//| and the higher-timeframe context of the inputs                   |
//+------------------------------------------------------------------+
void ButtonTimeframes(int &list[])
  {
   int wanted[6];
   wanted[0]=PERIOD_M5;
   wanted[1]=PERIOD_M15;
   wanted[2]=PERIOD_M30;
   wanted[3]=PERIOD_H1;
   wanted[4]=InpUseMTF ? (int)InpPrimaryTF : 0;     // 0: the chart timeframe
   wanted[5]=InpUseMTF ? (int)InpSecondaryTF : 0;
   int count=0;
   ArrayResize(list,0,6);
   for(int i=0; i<6; i++)
     {
      bool skip=(wanted[i]<=0);
      for(int j=0; j<count; j++)
         if(list[j]==wanted[i])
            skip=true;
      if(skip)
         continue;
      ArrayResize(list,count+1,6);
      int at=count;
      for(int k=count-1; k>=0; k--)
         if(list[k]>wanted[i])
           {
            list[k+1]=list[k];
            at=k;
           }
      list[at]=wanted[i];
      count++;
     }
  }
//+------------------------------------------------------------------+
//| Tells the engines which button timeframes are switched on        |
//+------------------------------------------------------------------+
void ApplyButtons()
  {
   int count=g_render.ButtonCount();
   for(int k=0; k<count; k++)
      g_mtf.SetWanted(g_render.ButtonTimeframe(k),g_render.ButtonOn(k));
  }
//+------------------------------------------------------------------+
//| Drawing style and data-window label of one bound buffer          |
//+------------------------------------------------------------------+
void StyleBuffer(const int index,const int arrow,const color shade,const string label)
  {
   if(arrow>0)
     {
      SetIndexStyle(index,DRAW_ARROW,EMPTY,1,shade);
      SetIndexArrow(index,arrow);
     }
   else
      SetIndexStyle(index,DRAW_NONE);
   SetIndexEmptyValue(index,EMPTY_VALUE);
   SetIndexLabel(index,label);
  }
//+------------------------------------------------------------------+
void BindBuffers()
  {
   SetIndexBuffer(0,BufBuyArrow);
   SetIndexBuffer(1,BufSellArrow);
   SetIndexBuffer(2,BufBuyEvents);
   SetIndexBuffer(3,BufSellEvents);
   SetIndexBuffer(4,BufSupportTop);
   SetIndexBuffer(5,BufSupportBottom);
   SetIndexBuffer(6,BufResistBottom);
   SetIndexBuffer(7,BufResistTop);
   SetIndexBuffer(8,BufNewScore);
   SetIndexBuffer(9,BufNewUpper);
   SetIndexBuffer(10,BufNewLower);
   SetIndexBuffer(11,BufMode);
   StyleBuffer(0,233,InpBuyColor,"RFI buy zone confirmed");
   StyleBuffer(1,234,InpSellColor,"RFI sell zone confirmed");
   StyleBuffer(2,0,clrNONE,"RFI buy event bits");
   StyleBuffer(3,0,clrNONE,"RFI sell event bits");
   StyleBuffer(4,0,clrNONE,"RFI support top");
   StyleBuffer(5,0,clrNONE,"RFI support bottom");
   StyleBuffer(6,0,clrNONE,"RFI resistance bottom");
   StyleBuffer(7,0,clrNONE,"RFI resistance top");
   StyleBuffer(8,0,clrNONE,"RFI new zone score (signed)");
   StyleBuffer(9,0,clrNONE,"RFI new zone upper");
   StyleBuffer(10,0,clrNONE,"RFI new zone lower");
   StyleBuffer(11,0,clrNONE,"RFI data mode (1 price, 2 tick, 3 real)");
  }
//+------------------------------------------------------------------+
int OnInit()
  {
   IndicatorShortName("RFI Levels Advanced");
   IndicatorDigits(Digits);
   BindBuffers();

   g_rfiLogLevel=InpLogLevel;
   ArrayResize(g_notes,0,4);

   RfiParams params;
   ReadParameters(params);
   RfiApplyPreset(params,(int)InpPreset);
   string corrections="";
   if(RfiSanitizeParams(params,corrections)>0)
     {
      RfiLog(RFI_LOG_ERROR,"inputs corrected: "+corrections);
      AddNote("Some inputs were corrected - see the Experts log");
     }

   g_flags.detectRetest=InpDetectRetest;
   g_flags.trackFirstTouch=InpTrackFirstTouch;
   g_flags.detectBroken=InpDetectBroken;
   g_flags.detectMirrored=InpDetectMirrored;

   int history=RfiMaxI(200,RfiMinI(InpHistoryBars,100000));
   int lowerHistory=RfiMaxI(200,RfiMinI(InpLowerHistoryBars,100000));
   int window=RfiMaxI(1,RfiMinI(InpLtfWindowBars,100));
   int buttons[];
   ButtonTimeframes(buttons);
   g_mtf.Init(Symbol(),Period(),params,g_flags,InpUseMTF,(int)InpPrimaryTF,
              (int)InpSecondaryTF,InpUseLowerConfirm,(int)InpLowerTF,history,
              lowerHistory,window,buttons);
   if(InpUseLowerConfirm && (int)InpLowerTF>Period())
      AddNote("Lower-TF confirmation off: "+RfiTfName((int)InpLowerTF)+" is higher than chart "+RfiTfName(Period()));

   string prefix=InpObjectPrefix;
   if(StringLen(prefix)<3)
      prefix="RFIA";
   prefix=StringSubstr(prefix,0,24);
   //--- '_' ends the prefix and occurs nowhere inside it, so one instance's
   //    prefix can never begin the object names of another instance
   StringReplace(prefix,"_","-");
   prefix+="_";
   RfiStyle style;
   ReadStyle(style);
   g_render.Init(style,prefix,Symbol(),Period(),Digits,
                 InpVolumeSource==RFI_VOLSRC_DECLARED_REAL);
   g_render.Remove();           // leftovers of an earlier run with this prefix
   //--- button choices are kept per chart and object prefix
   g_render.SetButtons(g_mtf,StringFormat("RFIV#%s#%08X#",IntegerToString(ChartID()),
                                          RfiTextHash(prefix)));
   ApplyButtons();

   RfiAlertSettings alerts;
   ReadAlerts(alerts);
   g_alerts.Init(alerts,prefix,Symbol(),Period());
   g_journal.Init(InpJournal,prefix,Symbol(),RfiTfName(Period()));

   g_started=false;
   g_dirty=true;
   g_writtenBuild=-1;
   g_written=0;
   g_lastWaitDraw=0;
   g_calcBars=0;
   g_calcTime=0;
   g_background=(color)ChartGetInteger(0,CHART_COLOR_BACKGROUND);
   EventSetTimer(2);
   return(INIT_SUCCEEDED);
  }
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   EventKillTimer();
   //--- button choices survive a timeframe change or a restart, but not new
   //    inputs, a template or the removal of the indicator
   if(reason==REASON_REMOVE || reason==REASON_PARAMETERS || reason==REASON_TEMPLATE)
      g_render.ForgetButtons();
   g_render.Remove();
   ChartRedraw();
   RfiLog(RFI_LOG_DEBUG,"removed, reason "+IntegerToString(reason));
  }
//+------------------------------------------------------------------+
void ClearShift(const int shift)
  {
   BufBuyArrow[shift]=EMPTY_VALUE;
   BufSellArrow[shift]=EMPTY_VALUE;
   BufBuyEvents[shift]=EMPTY_VALUE;
   BufSellEvents[shift]=EMPTY_VALUE;
   BufSupportTop[shift]=EMPTY_VALUE;
   BufSupportBottom[shift]=EMPTY_VALUE;
   BufResistBottom[shift]=EMPTY_VALUE;
   BufResistTop[shift]=EMPTY_VALUE;
   BufNewScore[shift]=EMPTY_VALUE;
   BufNewUpper[shift]=EMPTY_VALUE;
   BufNewLower[shift]=EMPTY_VALUE;
   BufMode[shift]=EMPTY_VALUE;
  }
//+------------------------------------------------------------------+
void WriteShift(const int shift,const RfiOutput &value)
  {
   BufBuyArrow[shift]=value.buyArrow;
   BufSellArrow[shift]=value.sellArrow;
   BufBuyEvents[shift]=(double)value.buyBits;
   BufSellEvents[shift]=(double)value.sellBits;
   BufSupportTop[shift]=value.supportTop;
   BufSupportBottom[shift]=value.supportBottom;
   BufResistBottom[shift]=value.resistBottom;
   BufResistTop[shift]=value.resistTop;
   BufNewScore[shift]=value.newScore;
   BufNewUpper[shift]=value.newUpper;
   BufNewLower[shift]=value.newLower;
   BufMode[shift]=(double)value.mode;
  }
//+------------------------------------------------------------------+
//| Copies per-bar outputs to the buffers. A value is written once   |
//| per build and is a function of bars up to its own bar only.      |
//+------------------------------------------------------------------+
void WriteBuffers()
  {
   int chart=g_mtf.ChartIndex();
   int size=ArraySize(BufBuyArrow);
   if(size<=0)
      return;
   if(g_mtf.m_series[chart].builds!=g_writtenBuild)
     {
      for(int s=0; s<size; s++)
         ClearShift(s);
      g_written=0;
      g_writtenBuild=g_mtf.m_series[chart].builds;
     }
   int total=ArraySize(g_mtf.m_series[chart].outputs);
   //--- bars that have not been evaluated stay empty
   if(total>0)
     {
      int newest=iBarShift(Symbol(),Period(),
                           g_mtf.m_series[chart].engine.BarTime(total-1),true);
      for(int s=0; s<newest && s<size; s++)
         ClearShift(s);
     }
   for(int t=g_written; t<total; t++)
     {
      int shift=iBarShift(Symbol(),Period(),g_mtf.m_series[chart].engine.BarTime(t),true);
      if(shift<0 || shift>=size)
         continue;
      WriteShift(shift,g_mtf.m_series[chart].outputs[t]);
     }
   g_written=total;
  }
//+------------------------------------------------------------------+
void HandleNotices()
  {
   int count=g_mtf.NoticeCount();
   for(int i=0; i<count; i++)
     {
      RfiNotice notice;
      g_mtf.GetNotice(i,notice);
      if(notice.zone<0 ||
         notice.zone>=g_mtf.m_series[notice.series].engine.ZoneCount())
         continue;
      RfiZone zone;
      g_mtf.m_series[notice.series].engine.GetZone(notice.zone,zone);
      int tf=g_mtf.m_series[notice.series].tf;
      int digits=g_mtf.m_series[notice.series].engine.PriceDigits();
      g_alerts.Handle(tf,zone,notice.type,notice.time,digits);
      g_journal.Event(RfiTfName(tf),zone,notice.type,notice.time,notice.price,digits);
     }
   g_mtf.ClearNotices();
  }
//+------------------------------------------------------------------+
void WriteJournal()
  {
   int handle=g_journal.BeginZones();
   if(handle<0)
      return;
   for(int s=0; s<g_mtf.m_count; s++)
      if(g_mtf.m_series[s].loaded && !g_mtf.m_series[s].extra)
         g_journal.WriteZones(handle,g_mtf.m_series[s].engine,
                              RfiTfName(g_mtf.m_series[s].tf));
   g_journal.EndZones(handle);
  }
//+------------------------------------------------------------------+
//| MetaTrader shifts the indicator buffers only before OnCalculate. |
//| Elsewhere they may be written only while the chart history still |
//| ends as it did during the last calculation.                      |
//+------------------------------------------------------------------+
bool BuffersMatchHistory()
  {
   return(iBars(Symbol(),Period())==g_calcBars &&
          iTime(Symbol(),Period(),0)==g_calcTime);
  }
//+------------------------------------------------------------------+
//| One processing step, shared by ticks and the timer               |
//+------------------------------------------------------------------+
bool Process(const bool calculating)
  {
   int changed=g_mtf.Update();
   bool ready=g_mtf.ChartReady();
   if(ready && (calculating || BuffersMatchHistory()))
      WriteBuffers();
   //--- notices hold zone indices, which a later rebuild of that timeframe
   //    invalidates: handle them now, even while the chart series still loads
   HandleNotices();
   if(ready && changed!=0 && g_journal.Enabled())
      WriteJournal();
   if(changed!=0)
      g_dirty=true;
   //--- while waiting for history the dashboard is refreshed once a second
   if(!ready && TimeLocal()!=g_lastWaitDraw)
     {
      g_lastWaitDraw=TimeLocal();
      g_dirty=true;
     }
   if(g_dirty)
     {
      g_render.Draw(g_mtf,g_flags,g_notes);
      g_dirty=false;
     }
   return(ready);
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
   if(rates_total<RFI_MIN_CHART_BARS)
      return(0);
   if(prev_calculated<=0 || prev_calculated>rates_total)
     {
      //--- the terminal asks for a full recalculation
      g_mtf.RequestChartRebuild();
      g_writtenBuild=-1;
     }
   g_calcBars=iBars(Symbol(),Period());
   g_calcTime=iTime(Symbol(),Period(),0);
   g_started=true;
   if(!Process(true))
      return(0);
   g_render.Relayout();         // a new price can change the scale
   return(rates_total);
  }
//+------------------------------------------------------------------+
void OnTimer()
  {
   //--- drives loading and confirmations when no ticks arrive
   if(!g_started)
      return;
   Process(false);
   g_render.Relayout();
  }
//+------------------------------------------------------------------+
void Redraw()
  {
   g_render.Draw(g_mtf,g_flags,g_notes);
  }
//+------------------------------------------------------------------+
//| After a button or key: compute newly requested timeframes and    |
//| draw the result                                                  |
//+------------------------------------------------------------------+
void RefreshView()
  {
   ApplyButtons();
   if(!g_started)
     {
      Redraw();
      return;
     }
   g_dirty=true;
   Process(false);
  }
//+------------------------------------------------------------------+
void OnChartEvent(const int id,const long &lparam,const double &dparam,
                  const string &sparam)
  {
   if(id==CHARTEVENT_OBJECT_CLICK)
     {
      if(g_render.Click(sparam))
         RefreshView();
      return;
     }
   if(id==CHARTEVENT_KEYDOWN)
     {
      if(lparam=='H')
        {
         g_render.TogglePanel();
         RefreshView();
        }
      if(lparam=='D')
        {
         g_render.ToggleZones();
         RefreshView();
        }
      return;
     }
   if(id==CHARTEVENT_CHART_CHANGE)
     {
      color background=(color)ChartGetInteger(0,CHART_COLOR_BACKGROUND);
      if(background!=g_background)
        {
         g_background=background;
         Redraw();
        }
      else
         g_render.Relayout();   // zoom, scroll or window size
     }
  }
//+------------------------------------------------------------------+
