//+------------------------------------------------------------------+
//|               Enhanced PriceAction MTFA Trading Bot v5.0        |
//|           With Advanced Trailing Stops & Profit Protection      |
//+------------------------------------------------------------------+
#property copyright "Enhanced Price Action & MTFA Bot v5.0"
#property link      ""
#property version   "5.00"
#property strict

#include <Trade/Trade.mqh>
#include <Trade/PositionInfo.mqh>
#include <Trade/AccountInfo.mqh>
#include <Trade/OrderInfo.mqh>

CTrade trade;
CPositionInfo position;
CAccountInfo account;
COrderInfo order;

//--- Input Parameters
input double RiskPercentage = 1.0;           // Risk percentage per trade
input int MagicNumber = 789456;              // Magic number
input ENUM_TIMEFRAMES TrendTF = PERIOD_H4;    // Trend direction timeframe
input ENUM_TIMEFRAMES PatternTF = PERIOD_H1;  // Pattern confirmation timeframe
input ENUM_TIMEFRAMES TriggerTF = PERIOD_M15; // Trigger signals timeframe
input ENUM_TIMEFRAMES EntryTF = PERIOD_M5;    // Precise entry execution timeframe
input int LookbackBars = 20;                 // Bars for analysis
input int MinCandleDistance = 3;             // Min bars between patterns
input double ATRMultiplier = 2.0;            // ATR multiplier for SL/TP
input int ATRPeriod = 14;                    // ATR calculation period
input int MaxPositions = 1;                  // Max positions per direction

//--- Pattern Detection Parameters
input bool UseEngulfingPatterns = true;      // Enable engulfing patterns
input bool UsePinBars = true;                // Enable pin bar patterns
input bool UseInsideBars = true;             // Enable inside bar patterns
input bool UseMorningStars = false;          // Enable morning/evening star patterns

//--- DEBUG OPTIONS (SET THESE FOR TESTING)
input bool EnableDebugPrints = true;         // Enable detailed debug output
input bool UseRelaxedConfluence = true;      // Use relaxed confluence requirements
input bool SkipSessionFilter = true;         // Skip session filtering for testing
input bool TestModeMinimalChecks = false;    // Minimal checks for maximum trades
input bool ForceTradeMode = false;           // Force test trades every X ticks

//--- Trading Session Parameters
input bool TradeLondonSession = true;        // Trade during London session
input bool TradeNYSession = true;            // Trade during New York session
input bool TradeOverlapSession = true;       // Trade during London-NY overlap
input bool TradeAsianSession = true;         // Trade during Asian session
input int LondonStartHour = 8;               // London session start (GMT)
input int LondonEndHour = 17;                // London session end (GMT)
input int NYStartHour = 13;                  // NY session start (GMT)
input int NYEndHour = 22;                    // NY session end (GMT)
input int AsianStartHour = 0;                // Asian session start (GMT)
input int AsianEndHour = 8;                  // Asian session end (GMT)

//--- ADVANCED PROFIT MANAGEMENT PARAMETERS
input bool UsePartialTakeProfit = false;     // Enable partial take profit (legacy)
input bool UsePartialClose = true;           // Close portion of position at targets
input double PartialCloseAtPips = 25.0;      // First partial close at this profit
input double PartialClosePercent = 50.0;     // Percentage to close at first target
input double SecondPartialCloseAtPips = 50.0;// Second partial close at this profit
input double SecondClosePercent = 25.0;      // Percentage to close at second target

//--- TRAILING STOP PARAMETERS (NEW)
input bool EnableTrailingStop = true;        // Enable trailing stop system
input double TrailStartPips = 20.0;          // Pips profit to start trailing
input double TrailStopPips = 10.0;           // Pips to protect when trailing
input double TrailingStep = 5.0;             // Pips to move stop each step
input bool UseATRTrailing = true;            // Use ATR for trailing distance
input double ATRTrailingMultiplier = 1.5;    // ATR multiplier for trailing

//--- PROFIT PROTECTION PARAMETERS (NEW)
input bool EnableProfitProtection = true;    // Move to breakeven at profit level
input double BreakevenAtPips = 15.0;         // Move SL to breakeven at this profit
input double LockInPips = 5.0;               // Lock in this many pips at breakeven

//--- DYNAMIC TAKE PROFIT PARAMETERS (NEW)
input bool UseDynamicTP = true;              // Adjust TP based on volatility
input double MinTPMultiplier = 1.5;          // Minimum R:R ratio
input double MaxTPMultiplier = 3.0;          // Maximum R:R ratio
input bool UseSupportResistanceForTP = true; // Use S/R levels for TP

//--- Global Variables
double trendTF_high[], trendTF_low[], trendTF_close[], trendTF_open[];
datetime trendTF_time[];
double patternTF_high[], patternTF_low[], patternTF_close[], patternTF_open[];
datetime patternTF_time[];
double triggerTF_high[], triggerTF_low[], triggerTF_close[], triggerTF_open[];
datetime triggerTF_time[];
double entryTF_high[], entryTF_low[], entryTF_close[], entryTF_open[];
datetime entryTF_time[];

int atrHandle;
double atrBuffer[];

//--- Trading Session Variables
bool isLondonSession = false;
bool isNYSession = false;
bool isOverlapSession = false;
bool isAsianSession = false;
bool isTradingTime = false;
string currentSessionName = "";

//--- Debug Variables
int debugTickCount = 0;
datetime lastAnalysisTime = 0;
datetime lastTradeTime = 0;

//--- Profit Management Variables
struct PartialTPInfo {
    ulong ticket;
    double entryPrice;
    double originalLotSize;
    double currentLotSize;
    int partialTPCount;
    double nextTPLevel;
    bool isBuy;
};

PartialTPInfo partialTPList[];

//--- Trailing Stop Structure (NEW)
struct TrailingPosition {
    ulong ticket;
    double entryPrice;
    double originalSL;
    double originalTP;
    double bestPrice;
    double currentSL;
    bool isActive;
    bool isBuy;
    datetime lastTrailTime;
    bool breakevenReached;
};

TrailingPosition trailingPositions[];

//--- Price Action Pattern Structure
struct PriceActionSignal {
    bool isBullish;
    bool isBearish;
    double strength;
    string patternName;
    int barsAgo;
};

//--- Multi-Timeframe Analysis Structure
struct MTFAnalysis {
    bool trendTF_Bullish;
    bool trendTF_Bearish;
    double trendStrength;
    bool patternTF_Valid;
    string patternType;
    double patternStrength;
    bool triggerTF_BuySignal;
    bool triggerTF_SellSignal;
    double triggerStrength;
    bool entryTF_BuyReady;
    bool entryTF_SellReady;
    double entryTF_OptimalPrice;
    double entryTF_StopLevel;
};

PriceActionSignal priceAction;
MTFAnalysis mtfAnalysis;

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit() {
    Print("=== INITIALIZING ENHANCED TRADING BOT v5.0 ===");
    Print("Advanced Features: Trailing Stops, Profit Protection, Dynamic TP");
    Print("Debug Mode: ", EnableDebugPrints ? "ON" : "OFF");
    Print("Trailing Stop: ", EnableTrailingStop ? "ON" : "OFF");
    Print("Profit Protection: ", EnableProfitProtection ? "ON" : "OFF");
    Print("Dynamic TP: ", UseDynamicTP ? "ON" : "OFF");
    
    // Initialize ATR indicator
    atrHandle = iATR(_Symbol, PatternTF, ATRPeriod);
    if(atrHandle == INVALID_HANDLE) {
        Print("ERROR: Failed to create ATR indicator");
        return INIT_FAILED;
    }
    Print("✓ ATR indicator created successfully");
    
    // Set arrays as series
    ArraySetAsSeries(trendTF_high, true);
    ArraySetAsSeries(trendTF_low, true);
    ArraySetAsSeries(trendTF_close, true);
    ArraySetAsSeries(trendTF_open, true);
    ArraySetAsSeries(trendTF_time, true);
    
    ArraySetAsSeries(patternTF_high, true);
    ArraySetAsSeries(patternTF_low, true);
    ArraySetAsSeries(patternTF_close, true);
    ArraySetAsSeries(patternTF_open, true);
    ArraySetAsSeries(patternTF_time, true);
    
    ArraySetAsSeries(triggerTF_high, true);
    ArraySetAsSeries(triggerTF_low, true);
    ArraySetAsSeries(triggerTF_close, true);
    ArraySetAsSeries(triggerTF_open, true);
    ArraySetAsSeries(triggerTF_time, true);
    
    ArraySetAsSeries(entryTF_high, true);
    ArraySetAsSeries(entryTF_low, true);
    ArraySetAsSeries(entryTF_close, true);
    ArraySetAsSeries(entryTF_open, true);
    ArraySetAsSeries(entryTF_time, true);
    
    ArraySetAsSeries(atrBuffer, true);
    Print("✓ Arrays initialized as series");
    
    // Initialize arrays
    ArrayResize(partialTPList, 0);
    ArrayResize(trailingPositions, 0);
    
    // Check historical data
    Print("Checking historical data availability...");
    int barsNeeded = TestModeMinimalChecks ? 10 : LookbackBars + 10;
    
    int trendBars = Bars(_Symbol, TrendTF);
    int patternBars = Bars(_Symbol, PatternTF);
    int triggerBars = Bars(_Symbol, TriggerTF);
    int entryBars = Bars(_Symbol, EntryTF);
    
    Print("Available bars - Trend: ", trendBars, " | Pattern: ", patternBars, 
          " | Trigger: ", triggerBars, " | Entry: ", entryBars, " | Need: ", barsNeeded);
    
    if(trendBars < barsNeeded || patternBars < barsNeeded || 
       triggerBars < barsNeeded || entryBars < barsNeeded) {
        Print("WARNING: Insufficient historical data");
        if(!TestModeMinimalChecks) {
            return INIT_FAILED;
        }
        Print("Continuing in test mode with minimal data...");
    }
    Print("✓ Historical data check passed");
    
    // Set trade parameters
    trade.SetExpertMagicNumber(MagicNumber);
    trade.SetMarginMode();
    trade.SetTypeFillingBySymbol(_Symbol);
    trade.SetDeviationInPoints(50);
    
    // Print symbol information
    Print("=== SYMBOL INFORMATION ===");
    Print("Symbol: ", _Symbol);
    Print("Digits: ", _Digits);
    Print("Point: ", _Point);
    Print("Min Lot: ", SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN));
    Print("Max Lot: ", SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX));
    Print("Lot Step: ", SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP));
    Print("Stops Level: ", SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL));
    Print("Tick Size: ", SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE));
    Print("Tick Value: ", SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE));
    Print("Current Bid: ", SymbolInfoDouble(_Symbol, SYMBOL_BID));
    Print("Current Ask: ", SymbolInfoDouble(_Symbol, SYMBOL_ASK));
    Print("Account Balance: ", account.Balance());
    Print("Account Equity: ", account.Equity());
    Print("Account Free Margin: ", account.FreeMargin());
    
    Print("=== ADVANCED FEATURES ACTIVATED ===");
    if(EnableTrailingStop) {
        Print("- Trailing Stop: Start at ", TrailStartPips, " pips, protect ", TrailStopPips, " pips");
        if(UseATRTrailing) Print("- ATR Trailing: Yes (Multiplier: ", ATRTrailingMultiplier, ")");
    }
    if(EnableProfitProtection) {
        Print("- Profit Protection: Breakeven at ", BreakevenAtPips, " pips, lock ", LockInPips, " pips");
    }
    if(UsePartialClose) {
        Print("- Partial Close: First at ", PartialCloseAtPips, " pips (", PartialClosePercent, "%), Second at ", SecondPartialCloseAtPips, " pips (", SecondClosePercent, "%)");
    }
    if(UseDynamicTP) {
        Print("- Dynamic TP: R:R Range ", MinTPMultiplier, "-", MaxTPMultiplier, ":1");
    }
    
    Print("=== INITIALIZATION COMPLETED ===");
    return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason) {
    if(atrHandle != INVALID_HANDLE)
        IndicatorRelease(atrHandle);
    Print("EA deinitialized. Reason: ", reason);
}

//+------------------------------------------------------------------+
//| Expert tick function                                            |
//+------------------------------------------------------------------+
void OnTick() {
    static datetime lastBarTime = 0;
    datetime currentBarTime = iTime(_Symbol, EntryTF, 0);
    
    debugTickCount++;
    
    // Force trade mode for immediate testing
    if(ForceTradeMode && debugTickCount % 200 == 0) {
        ExecuteForceTestTrade();
        return;
    }
    
    // Process trailing stops and profit protection on every tick
    if(EnableTrailingStop) ManageTrailingStops();
    if(EnableProfitProtection) ManageProfitProtection();
    
    // Process partial closes on every tick
    if(UsePartialClose) ManagePartialCloses();
    
    // Process only on new bar for analysis
    if(currentBarTime == lastBarTime) return;
    lastBarTime = currentBarTime;
    
    if(EnableDebugPrints && debugTickCount % 5 == 0) {
        Print("=== NEW BAR #", debugTickCount/5, " | Time: ", TimeToString(currentBarTime), " ===");
    }
    
    // Update trading session
    UpdateTradingSession();
    
    // Skip session check if testing
    if(!SkipSessionFilter && !isTradingTime) {
        if(EnableDebugPrints && debugTickCount % 20 == 0) {
            Print("Waiting for trading session. Current: ", currentSessionName);
        }
        return;
    }
    
    // Update market data
    if(!UpdateAllTimeframeData()) {
        if(EnableDebugPrints) Print("Failed to update market data");
        return;
    }
    
    // Process partial take profits (legacy)
    if(UsePartialTakeProfit) {
        ProcessPartialTakeProfits();
    }
    
    // Main analysis and trading logic
    AnalyzeMultiTimeframeStructure();
    DetectPriceActionPatterns();
    CheckHybridTradeEntries();
    
    // Print analysis every few bars
    if(EnableDebugPrints && debugTickCount % 20 == 0) {
        PrintDetailedAnalysis();
    }
}

//+------------------------------------------------------------------+
//| Update all timeframe data                                        |
//+------------------------------------------------------------------+
bool UpdateAllTimeframeData() {
    int barsNeeded = TestModeMinimalChecks ? 10 : LookbackBars + 10;
    
    // Trend timeframe
    if(CopyHigh(_Symbol, TrendTF, 0, barsNeeded, trendTF_high) < barsNeeded ||
       CopyLow(_Symbol, TrendTF, 0, barsNeeded, trendTF_low) < barsNeeded ||
       CopyClose(_Symbol, TrendTF, 0, barsNeeded, trendTF_close) < barsNeeded ||
       CopyOpen(_Symbol, TrendTF, 0, barsNeeded, trendTF_open) < barsNeeded) {
        return false;
    }
    
    // Pattern timeframe
    if(CopyHigh(_Symbol, PatternTF, 0, barsNeeded, patternTF_high) < barsNeeded ||
       CopyLow(_Symbol, PatternTF, 0, barsNeeded, patternTF_low) < barsNeeded ||
       CopyClose(_Symbol, PatternTF, 0, barsNeeded, patternTF_close) < barsNeeded ||
       CopyOpen(_Symbol, PatternTF, 0, barsNeeded, patternTF_open) < barsNeeded) {
        return false;
    }
    
    // Trigger timeframe
    if(CopyHigh(_Symbol, TriggerTF, 0, barsNeeded, triggerTF_high) < barsNeeded ||
       CopyLow(_Symbol, TriggerTF, 0, barsNeeded, triggerTF_low) < barsNeeded ||
       CopyClose(_Symbol, TriggerTF, 0, barsNeeded, triggerTF_close) < barsNeeded ||
       CopyOpen(_Symbol, TriggerTF, 0, barsNeeded, triggerTF_open) < barsNeeded) {
        return false;
    }
    
    // Entry timeframe
    if(CopyHigh(_Symbol, EntryTF, 0, barsNeeded, entryTF_high) < barsNeeded ||
       CopyLow(_Symbol, EntryTF, 0, barsNeeded, entryTF_low) < barsNeeded ||
       CopyClose(_Symbol, EntryTF, 0, barsNeeded, entryTF_close) < barsNeeded ||
       CopyOpen(_Symbol, EntryTF, 0, barsNeeded, entryTF_open) < barsNeeded) {
        return false;
    }
    
    // ATR data
    if(CopyBuffer(atrHandle, 0, 0, 5, atrBuffer) < 5) {
        return false;
    }
    
    return true;
}

//+------------------------------------------------------------------+
//| Update trading session status                                    |
//+------------------------------------------------------------------+
void UpdateTradingSession() {
    datetime currentTime = TimeCurrent();
    MqlDateTime timeStruct;
    TimeToStruct(currentTime, timeStruct);
    int currentHour = timeStruct.hour;
    
    // Reset flags
    isLondonSession = false;
    isNYSession = false;
    isAsianSession = false;
    isOverlapSession = false;
    
    // Check sessions
    if(TradeAsianSession) {
        isAsianSession = (currentHour >= AsianStartHour && currentHour < AsianEndHour);
    }
    
    if(TradeLondonSession) {
        isLondonSession = (currentHour >= LondonStartHour && currentHour < LondonEndHour);
    }
    
    if(TradeNYSession) {
        isNYSession = (currentHour >= NYStartHour && currentHour < NYEndHour);
    }
    
    if(TradeOverlapSession && isLondonSession && isNYSession) {
        isOverlapSession = true;
    }
    
    // Determine trading time
    isTradingTime = false;
    currentSessionName = "Outside Session";
    
    if(isOverlapSession) {
        isTradingTime = true;
        currentSessionName = "London-NY Overlap";
    } else if(isLondonSession) {
        isTradingTime = true;
        currentSessionName = "London Session";
    } else if(isNYSession) {
        isTradingTime = true;
        currentSessionName = "New York Session";
    } else if(isAsianSession) {
        isTradingTime = true;
        currentSessionName = "Asian Session";
    }
    
    if(SkipSessionFilter) {
        isTradingTime = true;
        currentSessionName += " (Filter Skipped)";
    }
}

//+------------------------------------------------------------------+
//| Force test trade for immediate results                           |
//+------------------------------------------------------------------+
void ExecuteForceTestTrade() {
    if(PositionsTotal() > 0) return;
    
    double currentPrice = SymbolInfoDouble(_Symbol, SYMBOL_BID);
    double askPrice = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
    double sl, tp;
    bool executeBuy = (debugTickCount % 400 < 200);
    
    if(executeBuy) {
        sl = currentPrice - 50 * _Point;
        tp = currentPrice + 100 * _Point;
        
        if(trade.Buy(0.01, _Symbol, 0, sl, tp, "FORCE TEST BUY")) {
            Print("✓ FORCE TEST BUY EXECUTED | Price: ", currentPrice, " | SL: ", sl, " | TP: ", tp);
        } else {
            Print("✗ FORCE TEST BUY FAILED: ", GetLastError());
        }
    } else {
        sl = askPrice + 50 * _Point;
        tp = askPrice - 100 * _Point;
        
        if(trade.Sell(0.01, _Symbol, 0, sl, tp, "FORCE TEST SELL")) {
            Print("✓ FORCE TEST SELL EXECUTED | Price: ", askPrice, " | SL: ", sl, " | TP: ", tp);
        } else {
            Print("✗ FORCE TEST SELL FAILED: ", GetLastError());
        }
    }
}

//+------------------------------------------------------------------+
//| Analyze multi-timeframe structure                                |
//+------------------------------------------------------------------+
void AnalyzeMultiTimeframeStructure() {
    // Reset analysis
    ZeroMemory(mtfAnalysis);
    
    // Simple trend analysis
    if(ArraySize(trendTF_close) >= 10) {
        double ma_fast = CalculateSimpleMA(trendTF_close, 5, 0);
        double ma_slow = CalculateSimpleMA(trendTF_close, 10, 0);
        double ma_fast_prev = CalculateSimpleMA(trendTF_close, 5, 3);
        double ma_slow_prev = CalculateSimpleMA(trendTF_close, 10, 3);
        
        if(ma_fast > ma_slow && ma_fast > ma_fast_prev) {
            mtfAnalysis.trendTF_Bullish = true;
            mtfAnalysis.trendStrength = 0.7;
        } else if(ma_fast < ma_slow && ma_fast < ma_fast_prev) {
            mtfAnalysis.trendTF_Bearish = true;
            mtfAnalysis.trendStrength = 0.7;
        }
    }
    
    // Pattern validation
    if(priceAction.strength >= (UseRelaxedConfluence ? 0.4 : 0.7)) {
        mtfAnalysis.patternTF_Valid = true;
        mtfAnalysis.patternType = priceAction.patternName;
        mtfAnalysis.patternStrength = priceAction.strength;
    }
    
    // Trigger signals - simplified momentum
    if(ArraySize(triggerTF_close) >= 3) {
        bool bullMomentum = (triggerTF_close[0] > triggerTF_close[1]) && 
                           (triggerTF_close[1] > triggerTF_close[2]);
        bool bearMomentum = (triggerTF_close[0] < triggerTF_close[1]) && 
                           (triggerTF_close[1] < triggerTF_close[2]);
        
        if(bullMomentum) {
            mtfAnalysis.triggerTF_BuySignal = true;
            mtfAnalysis.triggerStrength = 0.6;
        }
        if(bearMomentum) {
            mtfAnalysis.triggerTF_SellSignal = true;
            mtfAnalysis.triggerStrength = 0.6;
        }
    }
    
    // Entry readiness
    if(TestModeMinimalChecks || UseRelaxedConfluence) {
        mtfAnalysis.entryTF_BuyReady = mtfAnalysis.triggerTF_BuySignal;
        mtfAnalysis.entryTF_SellReady = mtfAnalysis.triggerTF_SellSignal;
    }
}

//+------------------------------------------------------------------+
//| Detect price action patterns                                     |
//+------------------------------------------------------------------+
void DetectPriceActionPatterns() {
    // Reset pattern
    ZeroMemory(priceAction);
    
    // Try different patterns
    PriceActionSignal bestPattern;
    bestPattern.strength = 0.0;
    
    if(UseEngulfingPatterns) {
        PriceActionSignal engulfing = DetectEngulfingPattern();
        if(engulfing.strength > bestPattern.strength) {
            bestPattern = engulfing;
        }
    }
    
    if(UsePinBars) {
        PriceActionSignal pinBar = DetectPinBarPattern();
        if(pinBar.strength > bestPattern.strength) {
            bestPattern = pinBar;
        }
    }
    
    if(UseInsideBars) {
        PriceActionSignal insideBar = DetectInsideBarPattern();
        if(insideBar.strength > bestPattern.strength) {
            bestPattern = insideBar;
        }
    }
    
    // Simple momentum pattern in test mode
    if(TestModeMinimalChecks && bestPattern.strength < 0.5) {
        if(ArraySize(patternTF_close) >= 3) {
            // 3-bar momentum patterns
            if(patternTF_close[0] > patternTF_close[1] && patternTF_close[1] > patternTF_close[2]) {
                bestPattern.isBullish = true;
                bestPattern.strength = 0.6;
                bestPattern.patternName = "3-Bar Bull Momentum";
                bestPattern.barsAgo = 0;
            } else if(patternTF_close[0] < patternTF_close[1] && patternTF_close[1] < patternTF_close[2]) {
                bestPattern.isBearish = true;
                bestPattern.strength = 0.6;
                bestPattern.patternName = "3-Bar Bear Momentum";
                bestPattern.barsAgo = 0;
            }
        }
    }
    
    // Update global pattern
    priceAction = bestPattern;
}

//+------------------------------------------------------------------+
//| Detect engulfing patterns                                        |
//+------------------------------------------------------------------+
PriceActionSignal DetectEngulfingPattern() {
    PriceActionSignal signal;
    
    if(ArraySize(patternTF_close) < 3) return signal;
    
    // Bullish engulfing
    if(patternTF_close[2] < patternTF_open[2] &&  // Previous bearish
       patternTF_close[1] > patternTF_open[1] &&  // Current bullish
       patternTF_open[1] <= patternTF_close[2] &&  
       patternTF_close[1] >= patternTF_open[2]) {
        
        double prevBody = MathAbs(patternTF_open[2] - patternTF_close[2]);
        double currBody = MathAbs(patternTF_open[1] - patternTF_close[1]);
        double ratio = prevBody > 0 ? currBody / prevBody : 1.0;
        
        double minRatio = UseRelaxedConfluence ? 0.8 : 1.2;
        if(ratio >= minRatio) {
            signal.isBullish = true;
            signal.strength = MathMin(ratio / 2.0, 1.0);
            signal.patternName = "Bullish Engulfing";
            signal.barsAgo = 1;
        }
    }
    
    // Bearish engulfing
    if(patternTF_close[2] > patternTF_open[2] &&  // Previous bullish
       patternTF_close[1] < patternTF_open[1] &&  // Current bearish
       patternTF_open[1] >= patternTF_close[2] &&  
       patternTF_close[1] <= patternTF_open[2]) {
        
        double prevBody = MathAbs(patternTF_open[2] - patternTF_close[2]);
        double currBody = MathAbs(patternTF_open[1] - patternTF_close[1]);
        double ratio = prevBody > 0 ? currBody / prevBody : 1.0;
        
        double minRatio = UseRelaxedConfluence ? 0.8 : 1.2;
        if(ratio >= minRatio) {
            signal.isBearish = true;
            signal.strength = MathMin(ratio / 2.0, 1.0);
            signal.patternName = "Bearish Engulfing";
            signal.barsAgo = 1;
        }
    }
    
    return signal;
}

//+------------------------------------------------------------------+
//| Detect pin bar patterns                                          |
//+------------------------------------------------------------------+
PriceActionSignal DetectPinBarPattern() {
    PriceActionSignal signal;
    
    if(ArraySize(patternTF_close) < 2) return signal;
    
    for(int i = 1; i <= 2; i++) {
        if(i >= ArraySize(patternTF_close)) continue;
        
        double bodySize = MathAbs(patternTF_close[i] - patternTF_open[i]);
        double totalRange = patternTF_high[i] - patternTF_low[i];
        
        if(totalRange <= 0) continue;
        
        double upperWick = patternTF_high[i] - MathMax(patternTF_open[i], patternTF_close[i]);
        double lowerWick = MathMin(patternTF_open[i], patternTF_close[i]) - patternTF_low[i];
        
        double bodyRatio = bodySize / totalRange;
        double upperWickRatio = upperWick / totalRange;
        double lowerWickRatio = lowerWick / totalRange;
        
        double minWick = UseRelaxedConfluence ? 0.4 : 0.6;
        double maxBody = UseRelaxedConfluence ? 0.5 : 0.3;
        
        // Bullish pin (hammer)
        if(lowerWickRatio >= minWick && bodyRatio <= maxBody && upperWickRatio <= 0.3) {
            signal.isBullish = true;
            signal.strength = lowerWickRatio;
            signal.patternName = "Bullish Pin Bar";
            signal.barsAgo = i;
            break;
        }
        
        // Bearish pin (shooting star)
        if(upperWickRatio >= minWick && bodyRatio <= maxBody && lowerWickRatio <= 0.3) {
            signal.isBearish = true;
            signal.strength = upperWickRatio;
            signal.patternName = "Bearish Pin Bar";
            signal.barsAgo = i;
            break;
        }
    }
    
    return signal;
}

//+------------------------------------------------------------------+
//| Detect inside bar patterns                                       |
//+------------------------------------------------------------------+
PriceActionSignal DetectInsideBarPattern() {
    PriceActionSignal signal;
    
    if(ArraySize(patternTF_close) < 3) return signal;
    
    // Inside bar: Current bar within previous bar
    if(patternTF_high[1] <= patternTF_high[2] && patternTF_low[1] >= patternTF_low[2]) {
        double motherRange = patternTF_high[2] - patternTF_low[2];
        if(motherRange <= 0) return signal;
        
        double closePosition = (patternTF_close[1] - patternTF_low[2]) / motherRange;
        
        double bullThreshold = UseRelaxedConfluence ? 0.55 : 0.7;
        double bearThreshold = UseRelaxedConfluence ? 0.45 : 0.3;
        
        if(closePosition > bullThreshold) {
            signal.isBullish = true;
            signal.strength = closePosition;
            signal.patternName = "Bullish Inside Bar";
            signal.barsAgo = 1;
        } else if(closePosition < bearThreshold) {
            signal.isBearish = true;
            signal.strength = 1.0 - closePosition;
            signal.patternName = "Bearish Inside Bar";
            signal.barsAgo = 1;
        }
    }
    
    return signal;
}

//+------------------------------------------------------------------+
//| Check hybrid buy confluences                                     |
//+------------------------------------------------------------------+
bool CheckHybridBuyConfluences() {
    int confluences = 0;
    int required = UseRelaxedConfluence ? 2 : 4;
    
    // 1. Trend confluence
    if(mtfAnalysis.trendTF_Bullish || UseRelaxedConfluence) {
        confluences++;
    }
    
    // 2. Pattern confluence
    if((mtfAnalysis.patternTF_Valid && priceAction.isBullish) || TestModeMinimalChecks) {
        confluences++;
    }
    
    // 3. Trigger confluence
    if(mtfAnalysis.triggerTF_BuySignal) {
        confluences++;
    }
    
    // 4. Entry confluence
    if(mtfAnalysis.entryTF_BuyReady || TestModeMinimalChecks) {
        confluences++;
    }
    
    if(EnableDebugPrints && confluences >= required) {
        Print("BUY Confluences: ", confluences, "/", required, " | Pattern: ", mtfAnalysis.patternType);
    }
    
    return confluences >= required;
}

//+------------------------------------------------------------------+
//| Check hybrid sell confluences                                    |
//+------------------------------------------------------------------+
bool CheckHybridSellConfluences() {
    int confluences = 0;
    int required = UseRelaxedConfluence ? 2 : 4;
    
    // 1. Trend confluence
    if(mtfAnalysis.trendTF_Bearish || UseRelaxedConfluence) {
        confluences++;
    }
    
    // 2. Pattern confluence
    if((mtfAnalysis.patternTF_Valid && priceAction.isBearish) || TestModeMinimalChecks) {
        confluences++;
    }
    
    // 3. Trigger confluence
    if(mtfAnalysis.triggerTF_SellSignal) {
        confluences++;
    }
    
    // 4. Entry confluence
    if(mtfAnalysis.entryTF_SellReady || TestModeMinimalChecks) {
        confluences++;
    }
    
    if(EnableDebugPrints && confluences >= required) {
        Print("SELL Confluences: ", confluences, "/", required, " | Pattern: ", mtfAnalysis.patternType);
    }
    
    return confluences >= required;
}

//+------------------------------------------------------------------+
//| Check for hybrid trade entries                                   |
//+------------------------------------------------------------------+
void CheckHybridTradeEntries() {
    // Count existing positions
    int buyPositions = 0, sellPositions = 0;
    for(int i = 0; i < PositionsTotal(); i++) {
        if(position.SelectByIndex(i) && position.Symbol() == _Symbol && position.Magic() == MagicNumber) {
            if(position.PositionType() == POSITION_TYPE_BUY) buyPositions++;
            else if(position.PositionType() == POSITION_TYPE_SELL) sellPositions++;
        }
    }
    
    // Prevent too frequent trading
    datetime currentTime = TimeCurrent();
    if(currentTime - lastTradeTime < 300 && !TestModeMinimalChecks) {
        return;
    }
    
    double currentPrice = ArraySize(entryTF_close) > 0 ? entryTF_close[0] : SymbolInfoDouble(_Symbol, SYMBOL_BID);
    double askPrice = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
    
    // Check BUY signal
    if(buyPositions < MaxPositions) {
        bool buySignal = CheckHybridBuyConfluences();
        
        if(buySignal) {
            double lotSize = CalculateLotSize();
            double sl = CalculateStopLoss(askPrice, true);
            double tp = CalculateDynamicTakeProfit(askPrice, sl, true);
            
            string comment = StringFormat("%s|%s|B|TP=%.2f", 
                                        mtfAnalysis.patternType,
                                        currentSessionName,
                                        (tp - askPrice) / _Point);
            
            if(trade.Buy(lotSize, _Symbol, 0, sl, tp, comment)) {
                Print("✓ BUY ORDER EXECUTED: ", mtfAnalysis.patternType);
                Print("Entry: ", askPrice, " | SL: ", sl, " | TP: ", tp, " | Lot: ", lotSize);
                lastTradeTime = currentTime;
                
                // Initialize trailing for this position
                ulong ticket = trade.ResultOrder();
                if(ticket > 0) InitializeTrailingForPosition(ticket, askPrice, sl, tp, true);
            }
        }
    }
    
    // Check SELL signal
    if(sellPositions < MaxPositions) {
        bool sellSignal = CheckHybridSellConfluences();
        
        if(sellSignal) {
            double lotSize = CalculateLotSize();
            double sl = CalculateStopLoss(currentPrice, false);
            double tp = CalculateDynamicTakeProfit(currentPrice, sl, false);
            
            string comment = StringFormat("%s|%s|S|TP=%.2f", 
                                        mtfAnalysis.patternType,
                                        currentSessionName,
                                        (currentPrice - tp) / _Point);
            
            if(trade.Sell(lotSize, _Symbol, 0, sl, tp, comment)) {
                Print("✓ SELL ORDER EXECUTED: ", mtfAnalysis.patternType);
                Print("Entry: ", currentPrice, " | SL: ", sl, " | TP: ", tp, " | Lot: ", lotSize);
                lastTradeTime = currentTime;
                
                // Initialize trailing for this position
                ulong ticket = trade.ResultOrder();
                if(ticket > 0) InitializeTrailingForPosition(ticket, currentPrice, sl, tp, false);
            }
        }
    }
}

//+------------------------------------------------------------------+
//| TRAILING STOP MANAGEMENT FUNCTIONS (NEW)                         |
//+------------------------------------------------------------------+

//+------------------------------------------------------------------+
//| Check and manage trailing stops                                  |
//+------------------------------------------------------------------+
void ManageTrailingStops() {
    if(!EnableTrailingStop) return;
    
    for(int i = 0; i < PositionsTotal(); i++) {
        if(!position.SelectByIndex(i)) continue;
        if(position.Symbol() != _Symbol || position.Magic() != MagicNumber) continue;
        
        ulong ticket = position.Ticket();
        double currentPrice = position.PriceCurrent();
        double currentSL = position.StopLoss();
        double entryPrice = position.PriceOpen();
        double profitPips = MathAbs(entryPrice - currentPrice) / _Point;
        
        // Find or create trailing info
        int idx = FindTrailingIndex(ticket);
        if(idx < 0) {
            idx = InitializeTrailingForPosition(ticket, entryPrice, currentSL, position.TakeProfit(), 
                                               position.PositionType() == POSITION_TYPE_BUY);
            if(idx < 0) continue;
        }
        
        // Update best price
        if(trailingPositions[idx].isBuy) {
            if(currentPrice > trailingPositions[idx].bestPrice) {
                trailingPositions[idx].bestPrice = currentPrice;
            }
        } else {
            if(currentPrice < trailingPositions[idx].bestPrice) {
                trailingPositions[idx].bestPrice = currentPrice;
            }
        }
        
        // Check if we should start trailing
        double trailStartDistance = UseATRTrailing ? 
                                   (atrBuffer[0] * ATRTrailingMultiplier / _Point) : 
                                   TrailStartPips;
        
        if(profitPips >= trailStartDistance && !trailingPositions[idx].isActive) {
            trailingPositions[idx].isActive = true;
            if(EnableDebugPrints) {
                Print("Trailing activated for position ", ticket, 
                      " | Profit: ", profitPips, " pips");
            }
        }
        
        // Manage active trailing
        if(trailingPositions[idx].isActive) {
            ManageActiveTrailing(trailingPositions[idx], position);
        }
    }
}

//+------------------------------------------------------------------+
//| Initialize trailing for new position                             |
//+------------------------------------------------------------------+
int InitializeTrailingForPosition(ulong ticket, double entryPrice, double sl, double tp, bool isBuy) {
    int idx = ArraySize(trailingPositions);
    ArrayResize(trailingPositions, idx + 1);
    
    trailingPositions[idx].ticket = ticket;
    trailingPositions[idx].entryPrice = entryPrice;
    trailingPositions[idx].originalSL = sl;
    trailingPositions[idx].originalTP = tp;
    trailingPositions[idx].bestPrice = entryPrice;
    trailingPositions[idx].currentSL = sl;
    trailingPositions[idx].isActive = false;
    trailingPositions[idx].isBuy = isBuy;
    trailingPositions[idx].lastTrailTime = 0;
    trailingPositions[idx].breakevenReached = false;
    
    if(EnableDebugPrints) {
        Print("Trailing initialized for position ", ticket, " | Entry: ", entryPrice);
    }
    
    return idx;
}

//+------------------------------------------------------------------+
//| Manage active trailing stop                                      |
//+------------------------------------------------------------------+
void ManageActiveTrailing(TrailingPosition &trailInfo, CPositionInfo &pos) {
    datetime currentTime = TimeCurrent();
    
    // Avoid moving stop too frequently (minimum 30 seconds)
    if(currentTime - trailInfo.lastTrailTime < 30) return;
    
    double currentPrice = pos.PriceCurrent();
    double currentSL = pos.StopLoss();
    double newSL = currentSL;
    double trailDistance = UseATRTrailing ? 
                          (atrBuffer[0] * ATRTrailingMultiplier) : 
                          (TrailStopPips * _Point);
    
    if(trailInfo.isBuy) {
        // For buy positions
        double potentialSL = currentPrice - trailDistance;
        
        // First ensure we're protecting at least 10 pips
        double minProtectedPrice = trailInfo.entryPrice + (10 * _Point);
        
        if(potentialSL > newSL && potentialSL >= minProtectedPrice) {
            newSL = potentialSL;
        }
        
        // If we haven't reached breakeven+10 yet but price is good, set it
        if(!trailInfo.breakevenReached && currentPrice >= trailInfo.entryPrice + (TrailStartPips * _Point)) {
            newSL = MathMax(newSL, minProtectedPrice);
            trailInfo.breakevenReached = true;
        }
        
    } else {
        // For sell positions
        double potentialSL = currentPrice + trailDistance;
        
        // First ensure we're protecting at least 10 pips
        double maxProtectedPrice = trailInfo.entryPrice - (10 * _Point);
        
        if(potentialSL < newSL && potentialSL <= maxProtectedPrice) {
            newSL = potentialSL;
        }
        
        // If we haven't reached breakeven-10 yet but price is good, set it
        if(!trailInfo.breakevenReached && currentPrice <= trailInfo.entryPrice - (TrailStartPips * _Point)) {
            newSL = MathMin(newSL, maxProtectedPrice);
            trailInfo.breakevenReached = true;
        }
    }
    
    // Apply new stop loss if different and valid
    if(MathAbs(newSL - currentSL) > _Point * 1) { // Minimum 1 pip change
        if(trade.PositionModify(trailInfo.ticket, newSL, pos.TakeProfit())) {
            trailInfo.currentSL = newSL;
            trailInfo.lastTrailTime = currentTime;
            
            if(EnableDebugPrints) {
                double profitPips = trailInfo.isBuy ? 
                                   (currentPrice - trailInfo.entryPrice) / _Point :
                                   (trailInfo.entryPrice - currentPrice) / _Point;
                Print("Trailing stop moved: Ticket ", trailInfo.ticket,
                      " | Old SL: ", currentSL, " | New SL: ", newSL,
                      " | Price: ", currentPrice, " | Profit: ", profitPips, " pips");
            }
        }
    }
}

//+------------------------------------------------------------------+
//| Find trailing index by ticket                                    |
//+------------------------------------------------------------------+
int FindTrailingIndex(ulong ticket) {
    for(int i = 0; i < ArraySize(trailingPositions); i++) {
        if(trailingPositions[i].ticket == ticket) return i;
    }
    return -1;
}

//+------------------------------------------------------------------+
//| PROFIT PROTECTION FUNCTIONS (NEW)                                |
//+------------------------------------------------------------------+

//+------------------------------------------------------------------+
//| Manage profit protection                                         |
//+------------------------------------------------------------------+
void ManageProfitProtection() {
    if(!EnableProfitProtection) return;
    
    for(int i = 0; i < PositionsTotal(); i++) {
        if(!position.SelectByIndex(i)) continue;
        if(position.Symbol() != _Symbol || position.Magic() != MagicNumber) continue;
        
        ulong ticket = position.Ticket();
        double entryPrice = position.PriceOpen();
        double currentPrice = position.PriceCurrent();
        double currentSL = position.StopLoss();
        double profitPips = MathAbs(entryPrice - currentPrice) / _Point;
        
        // Check if we should move to breakeven + protection
        if(profitPips >= BreakevenAtPips) {
            double newSL;
            
            if(position.PositionType() == POSITION_TYPE_BUY) {
                // For buy positions
                if(currentSL < entryPrice) {
                    newSL = entryPrice + (LockInPips * _Point);
                    
                    // Don't move too close to current price
                    if(newSL < currentPrice - (5 * _Point)) {
                        if(trade.PositionModify(ticket, newSL, position.TakeProfit())) {
                            if(EnableDebugPrints) {
                                Print("Profit protection for BUY ", ticket,
                                      " | SL moved to: ", newSL, " | Locked: ", LockInPips, " pips");
                            }
                        }
                    }
                }
            } else {
                // For sell positions
                if(currentSL > entryPrice) {
                    newSL = entryPrice - (LockInPips * _Point);
                    
                    // Don't move too close to current price
                    if(newSL > currentPrice + (5 * _Point)) {
                        if(trade.PositionModify(ticket, newSL, position.TakeProfit())) {
                            if(EnableDebugPrints) {
                                Print("Profit protection for SELL ", ticket,
                                      " | SL moved to: ", newSL, " | Locked: ", LockInPips, " pips");
                            }
                        }
                    }
                }
            }
        }
    }
}

//+------------------------------------------------------------------+
//| PARTIAL CLOSE FUNCTIONS (NEW)                                    |
//+------------------------------------------------------------------+

//+------------------------------------------------------------------+
//| Manage partial closes                                            |
//+------------------------------------------------------------------+
void ManagePartialCloses() {
    if(!UsePartialClose) return;
    
    for(int i = PositionsTotal() - 1; i >= 0; i--) {
        if(!position.SelectByIndex(i)) continue;
        if(position.Symbol() != _Symbol || position.Magic() != MagicNumber) continue;
        
        ulong ticket = position.Ticket();
        double entryPrice = position.PriceOpen();
        double currentPrice = position.PriceCurrent();
        double profitPips = MathAbs(entryPrice - currentPrice) / _Point;
        double volume = position.Volume();
        
        // Find trailing info to check if already partially closed
        int trailIdx = FindTrailingIndex(ticket);
        if(trailIdx >= 0 && trailingPositions[trailIdx].isActive) {
            // Check for first partial close
            if(profitPips >= PartialCloseAtPips && 
               volume > SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN) * 2) {
                
                double closeVolume = volume * (PartialClosePercent / 100.0);
                closeVolume = NormalizeVolume(closeVolume);
                
                if(closeVolume > SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN)) {
                    if(trade.PositionClosePartial(ticket, closeVolume)) {
                        if(EnableDebugPrints) {
                            Print("Partial close executed for position ", ticket,
                                  " | Closed: ", closeVolume, " lots",
                                  " | Profit: ", profitPips, " pips");
                        }
                    }
                }
            }
            
            // Check for second partial close
            if(profitPips >= SecondPartialCloseAtPips && 
               volume > SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN) * 1.5) {
                
                double closeVolume = volume * (SecondClosePercent / 100.0);
                closeVolume = NormalizeVolume(closeVolume);
                
                if(closeVolume > SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN)) {
                    if(trade.PositionClosePartial(ticket, closeVolume)) {
                        if(EnableDebugPrints) {
                            Print("Second partial close for position ", ticket,
                                  " | Closed: ", closeVolume, " lots",
                                  " | Profit: ", profitPips, " pips");
                        }
                    }
                }
            }
        }
    }
}

//+------------------------------------------------------------------+
//| Normalize volume to valid lot size                               |
//+------------------------------------------------------------------+
double NormalizeVolume(double volume) {
    double minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
    double maxLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
    double lotStep = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
    
    if(minLot <= 0) minLot = 0.01;
    if(maxLot <= 0) maxLot = 100.0;
    if(lotStep <= 0) lotStep = 0.01;
    
    volume = MathMax(minLot, MathMin(maxLot, volume));
    volume = MathRound(volume / lotStep) * lotStep;
    
    return volume;
}

//+------------------------------------------------------------------+
//| DYNAMIC TAKE PROFIT FUNCTIONS (NEW)                              |
//+------------------------------------------------------------------+

//+------------------------------------------------------------------+
//| Calculate dynamic take profit                                    |
//+------------------------------------------------------------------+
double CalculateDynamicTakeProfit(double entryPrice, double stopLoss, bool isBuy) {
    double baseTP = CalculateTakeProfit(entryPrice, isBuy);
    
    if(!UseDynamicTP) return baseTP;
    
    // Calculate SL distance
    double slDistance = MathAbs(entryPrice - stopLoss);
    if(slDistance <= 0) return baseTP;
    
    // Adjust TP based on volatility
    double atrValue = ArraySize(atrBuffer) > 0 ? atrBuffer[0] : 50 * _Point;
    double volatilityRatio = atrValue / (50 * _Point);
    
    // Dynamic multiplier based on volatility
    double tpMultiplier = 2.0;
    if(volatilityRatio > 1.5) {
        tpMultiplier = MathMax(MinTPMultiplier, 1.5);
    } else if(volatilityRatio < 0.7) {
        tpMultiplier = MathMin(MaxTPMultiplier, 3.0);
    } else {
        tpMultiplier = (MinTPMultiplier + MaxTPMultiplier) / 2.0;
    }
    
    double tpDistance = slDistance * tpMultiplier;
    
    // Use support/resistance if enabled
    if(UseSupportResistanceForTP) {
        double srLevel = FindNearbySRLevel(entryPrice, isBuy, tpDistance);
        if(srLevel > 0) {
            double srDistance = MathAbs(entryPrice - srLevel);
            if(srDistance > slDistance * MinTPMultiplier) {
                tpDistance = MathMin(srDistance, slDistance * MaxTPMultiplier);
            }
        }
    }
    
    // Calculate TP price
    double tp;
    if(isBuy) {
        tp = entryPrice + tpDistance;
    } else {
        tp = entryPrice - tpDistance;
    }
    
    return NormalizeDouble(tp, _Digits);
}

//+------------------------------------------------------------------+
//| Find nearby support/resistance level                             |
//+------------------------------------------------------------------+
double FindNearbySRLevel(double entryPrice, bool isBuy, double initialDistance) {
    int lookback = 50;
    
    if(isBuy) {
        // For buy, find resistance above
        double nearestResistance = 0;
        double minDistance = 10000 * _Point;
        
        for(int i = 3; i < MathMin(lookback, ArraySize(patternTF_high)); i++) {
            // Simple swing high detection
            if(patternTF_high[i] > patternTF_high[i-1] && 
               patternTF_high[i] > patternTF_high[i-2] &&
               patternTF_high[i] > patternTF_high[i+1] &&
               patternTF_high[i] > patternTF_high[i+2]) {
                
                if(patternTF_high[i] > entryPrice) {
                    double distance = patternTF_high[i] - entryPrice;
                    if(distance < minDistance && distance > initialDistance * 0.8) {
                        minDistance = distance;
                        nearestResistance = patternTF_high[i];
                    }
                }
            }
        }
        
        return nearestResistance;
    } else {
        // For sell, find support below
        double nearestSupport = 0;
        double minDistance = 10000 * _Point;
        
        for(int i = 3; i < MathMin(lookback, ArraySize(patternTF_low)); i++) {
            // Simple swing low detection
            if(patternTF_low[i] < patternTF_low[i-1] && 
               patternTF_low[i] < patternTF_low[i-2] &&
               patternTF_low[i] < patternTF_low[i+1] &&
               patternTF_low[i] < patternTF_low[i+2]) {
                
                if(patternTF_low[i] < entryPrice) {
                    double distance = entryPrice - patternTF_low[i];
                    if(distance < minDistance && distance > initialDistance * 0.8) {
                        minDistance = distance;
                        nearestSupport = patternTF_low[i];
                    }
                }
            }
        }
        
        return nearestSupport;
    }
}

//+------------------------------------------------------------------+
//| UTILITY FUNCTIONS                                                |
//+------------------------------------------------------------------+

//+------------------------------------------------------------------+
//| Calculate lot size                                               |
//+------------------------------------------------------------------+
double CalculateLotSize() {
    double balance = account.Balance();
    if(balance <= 0) balance = 10000;
    
    double riskAmount = balance * (RiskPercentage / 100.0);
    double slDistance = 50 * _Point;
    
    if(ArraySize(atrBuffer) > 0 && atrBuffer[0] > 0) {
        slDistance = atrBuffer[0] * ATRMultiplier;
    }
    
    double tickValue = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
    double tickSize = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
    
    if(tickValue <= 0) tickValue = 1.0;
    if(tickSize <= 0) tickSize = _Point;
    
    double lotSize = 0.01;
    if(slDistance > 0) {
        lotSize = riskAmount / (slDistance / tickSize * tickValue);
    }
    
    // Apply constraints
    double minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
    double maxLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
    double lotStep = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
    
    if(minLot <= 0) minLot = 0.01;
    if(maxLot <= 0) maxLot = 100.0;
    if(lotStep <= 0) lotStep = 0.01;
    
    lotSize = MathMax(minLot, MathMin(maxLot, lotSize));
    lotSize = MathRound(lotSize / lotStep) * lotStep;
    
    if(lotSize < minLot) lotSize = minLot;
    
    return lotSize;
}

//+------------------------------------------------------------------+
//| Calculate stop loss                                              |
//+------------------------------------------------------------------+
double CalculateStopLoss(double entryPrice, bool isBuy) {
    double slDistance = 50 * _Point;
    
    if(ArraySize(atrBuffer) > 0 && atrBuffer[0] > 0) {
        slDistance = atrBuffer[0] * ATRMultiplier;
    }
    
    double minDistance = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point;
    if(minDistance > 0) {
        slDistance = MathMax(slDistance, minDistance + 10 * _Point);
    }
    
    double sl;
    if(isBuy) {
        sl = entryPrice - slDistance;
    } else {
        sl = entryPrice + slDistance;
    }
    
    return NormalizeDouble(sl, _Digits);
}

//+------------------------------------------------------------------+
//| Calculate take profit (basic)                                    |
//+------------------------------------------------------------------+
double CalculateTakeProfit(double entryPrice, bool isBuy) {
    double slDistance = 50 * _Point;
    
    if(ArraySize(atrBuffer) > 0 && atrBuffer[0] > 0) {
        slDistance = atrBuffer[0] * ATRMultiplier;
    }
    
    double rrRatio = 2.0;
    double tpDistance = slDistance * rrRatio;
    double tp;
    
    if(isBuy) {
        tp = entryPrice + tpDistance;
    } else {
        tp = entryPrice - tpDistance;
    }
    
    return NormalizeDouble(tp, _Digits);
}

//+------------------------------------------------------------------+
//| Calculate simple moving average                                  |
//+------------------------------------------------------------------+
double CalculateSimpleMA(double &price[], int period, int shift) {
    if(ArraySize(price) < period + shift) return 0.0;
    
    double sum = 0.0;
    for(int i = shift; i < period + shift; i++) {
        sum += price[i];
    }
    return sum / period;
}

//+------------------------------------------------------------------+
//| Print detailed analysis                                          |
//+------------------------------------------------------------------+
void PrintDetailedAnalysis() {
    Print("=== ANALYSIS SUMMARY ===");
    Print("Session: ", currentSessionName);
    Print("Trading Time: ", isTradingTime ? "YES" : "NO");
    
    if(priceAction.strength > 0) {
        Print("Pattern: ", priceAction.patternName, " | Strength: ", 
              DoubleToString(priceAction.strength, 2));
        Print("Direction: ", priceAction.isBullish ? "BULLISH" : 
              (priceAction.isBearish ? "BEARISH" : "NEUTRAL"));
    }
    
    Print("MTF Status:");
    Print("- Trend Bull: ", mtfAnalysis.trendTF_Bullish ? "YES" : "NO");
    Print("- Trend Bear: ", mtfAnalysis.trendTF_Bearish ? "YES" : "NO");
    Print("- Pattern Valid: ", mtfAnalysis.patternTF_Valid ? "YES" : "NO");
    Print("- Trigger Buy: ", mtfAnalysis.triggerTF_BuySignal ? "YES" : "NO");
    Print("- Trigger Sell: ", mtfAnalysis.triggerTF_SellSignal ? "YES" : "NO");
    
    Print("Positions: ", PositionsTotal());
    if(ArraySize(atrBuffer) > 0) {
        Print("ATR: ", DoubleToString(atrBuffer[0], _Digits));
    }
    Print("Balance: ", DoubleToString(account.Balance(), 2));
    Print("========================");
}

//+------------------------------------------------------------------+
//| LEGACY FUNCTIONS (for compatibility)                             |
//+------------------------------------------------------------------+
void ProcessPartialTakeProfits() {
    // Empty for now
    return;
}

void AddToPartialTPList(ulong ticket, double entryPrice, double lotSize, bool isBuy) {
    // Empty for now
    return;
}

void RemoveFromPartialTPList(ulong ticket) {
    // Empty for now
    return;
}

void CloseAllPositions(string reason, bool closeProfitableOnly = true) {
    for(int i = PositionsTotal() - 1; i >= 0; i--) {
        if(position.SelectByIndex(i) && position.Symbol() == _Symbol && position.Magic() == MagicNumber) {
            ulong ticket = position.Ticket();
            if(!trade.PositionClose(ticket)) {
                Print("Failed to close position ", ticket, ": ", GetLastError());
            } else {
                Print("Position ", ticket, " closed - ", reason);
            }
        }
    }
}
