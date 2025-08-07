//+------------------------------------------------------------------+
//|                                            TelegramAlert_MT5.mq5 |
//|                                        Copyright 2020, Assetbase |
//|                                         https://t.me/assetbaseTS |
//+------------------------------------------------------------------+
#property copyright "Copyright 2020, Assetbase"
#property link      "https://t.me/assetbaseTS"
#property version   "3.00"
#property strict

#include <Telegram.mqh>

//--- input parameters
input string InpChannelName="-1002563857196";//Channel Name
input string InpToken="8207482320:AAFGPbeclzjvcu6Mx1UG7stsYHmOLHG0Sz8";//Token
input string mySigalname = "Enter my signal name";
input string _template = ""; //TemplateName e.g ADX

input bool AlertonTelegram = true;
input bool UseFormat_forCopier = false;
input bool SendScreenShot = false;
input ENUM_TIMEFRAMES ScreenShotTimeFrame = PERIOD_CURRENT;
input bool MobileNotification = false;
input bool EmailNotification = false;
uint   ServerDelayMilliseconds = 300;
string AllowSymbols            = "";              // Allow Trading Symbols (Ex: EURUSDq,EURUSDx,EURUSDa)

CCustomBot bot;
bool checked;
uint   pushdelay     = 0;
bool   telegram_runningstatus = false;

int    ordersize            = 0;
int    orderids[];
double orderopenprice[];
double orderlot[];
double ordersl[];
double ordertp[];
long   ordermsgid[];
bool   orderchanged           = false;
bool   orderpartiallyclosed   = false;
int    orderpartiallyclosedid = -1;

int    prev_ordersize         = 0;

//--- Globales File
string local_symbolallow[];
int    symbolallow_size = 0;

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
  {
   return(INIT_SUCCEEDED);
  }

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   StopTelegramServer();
  }

//+------------------------------------------------------------------+
//| Helper: send message with debug and return msg id                |
//+------------------------------------------------------------------+
long SendMessageWithDebug(const string channel,const string message,long reply_to=0)
  {
   Print("📤 Attempting to send message...");
   Print("📱 Channel ID: ", channel);
   Print("💬 Message: ", message);

   int result;
   if(reply_to>0)
      result = bot.SendMessageReply(channel, message, reply_to);
   else
      result = bot.SendMessage(channel, message);

   Print("📊 SendMessage result: ", result);
   long msg_id = bot.LastMessageId();
   if(result==0)
     {
      Print("✅ Message sent successfully! New msg id:", msg_id);
      return msg_id;
     }
   return 0;
  }

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
  {
   if(DetectEnvironment() == false)
     {
      Alert("Error: The property is fail, please check and try again.");
      return;
     }

   StartTelegramServer();
  }

//+------------------------------------------------------------------+
//| ChartEvent function                                              |
//+------------------------------------------------------------------+
void OnChartEvent(const int id,const long &lparam,const double &dparam,const string &sparam)
  {
   if(id==CHARTEVENT_KEYDOWN &&
      lparam=='Q')
     {
      bot.SendMessage(InpChannelName,"ee\nAt:100\nDDDD");
     }
  }

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
bool DetectEnvironment()
  {
   pushdelay     = (ServerDelayMilliseconds > 0) ? ServerDelayMilliseconds : 10;
   telegram_runningstatus  = false;

// Load the Symbol allow map
   if(AllowSymbols != "")
     {
      string symboldata[];
      int    symbolsize = StringSplit(AllowSymbols, ',', symboldata);
      int    symbolindex = 0;

      ArrayResize(local_symbolallow, symbolsize);

      for(symbolindex=0; symbolindex<symbolsize; symbolindex++)
        {
         if(symboldata[symbolindex] == "")
            continue;

         local_symbolallow[symbolindex] = symboldata[symbolindex];
        }

      symbolallow_size = symbolsize;
     }

   return true;
  }

//+------------------------------------------------------------------+
//| Start the Telegram server                                        |
//+------------------------------------------------------------------+
int StartTelegramServer()
  {
   bot.Token(InpToken);
    if(!checked)
     {
      if(StringLen(InpChannelName)==0)
        {
         Print("Error: Channel name is empty");
         Sleep(10000);
         return (0);
        }

      int result=bot.GetMe();
      if(result==0)
        {
         Print("Bot name: ",bot.Name());
         checked=true;
        }
      else
        {
         Print("Error: ",GetErrorDescription(result));
         Sleep(10000);
         return(0);
        }
     }

   GetCurrentOrdersOnStart();

   int  changed     = 0;
   uint delay   =    pushdelay;
   uint ticketstart = 0;
   uint tickcount   = 0;

   telegram_runningstatus = true;

   while(!IsStopped())
     {
      ticketstart = GetTickCount();
      changed = GetCurrentOrdersOnTicket();

      if(changed > 0)
         UpdateCurrentOrdersOnTicket();

      tickcount = GetTickCount() - ticketstart;

      if(delay > tickcount)
         Sleep(delay-tickcount-2);
     }

   return(0);
  }

//+------------------------------------------------------------------+
//| Stop the Telegram server                                         |
//+------------------------------------------------------------------+
void StopTelegramServer()
  {
   ArrayFree(orderids);
   ArrayFree(orderopenprice);
   ArrayFree(orderlot);
   ArrayFree(ordersl);
   ArrayFree(ordertp);
   ArrayFree(ordermsgid);
   ArrayFree(local_symbolallow);

   telegram_runningstatus = false;
  }

//+------------------------------------------------------------------+
//| Get all of the orders                                            |
//+------------------------------------------------------------------+
void GetCurrentOrdersOnStart()
  {
   prev_ordersize = 0;
   ordersize      = GetTotalOrders(); // MT5 adaptation

   if(ordersize == prev_ordersize)
      return;

   if(ordersize > 0)
     {
      ArrayResize(orderids, ordersize);
      ArrayResize(orderopenprice, ordersize);
      ArrayResize(orderlot, ordersize);
      ArrayResize(ordersl, ordersize);
      ArrayResize(ordertp, ordersize);
      ArrayResize(ordermsgid, ordersize);
     }

   prev_ordersize = ordersize;

   int orderindex = 0;

// Save the orders to cache
   for(orderindex=0; orderindex<ordersize; orderindex++)
     {
      if(SelectOrderByIndex(orderindex) == false) // MT5 adaptation
         continue;

      orderids[orderindex]       = OrderGetInteger(ORDER_TICKET);
      orderopenprice[orderindex] = OrderGetDouble(ORDER_PRICE_OPEN);
      orderlot[orderindex]       = OrderGetDouble(ORDER_VOLUME_INITIAL);
      ordersl[orderindex]        = OrderGetDouble(ORDER_SL);
      ordertp[orderindex]        = OrderGetDouble(ORDER_TP);
//      ordermsgid[orderindex]     = 0;
     }
  }

//+------------------------------------------------------------------+
//| Get all of the orders                                            |
//+------------------------------------------------------------------+
int GetCurrentOrdersOnTicket()
  {
   ordersize = GetTotalOrders(); // MT5 adaptation

   int changed = 0;

   if(ordersize > prev_ordersize)
     {
      // Trade has been added
      changed = PushOrderOpen();
      if(ArraySize(ordermsgid) < ordersize)
         ArrayResize(ordermsgid, ordersize);
     }
   else
      if(ordersize < prev_ordersize)
        {
         // Trade has been closed
         changed = PushOrderClosed();
        }
      else
         if(ordersize == prev_ordersize)
           {
            // Trade has been modify
            changed = PushOrderModify();
           }

   return changed;
  }

//+------------------------------------------------------------------+
//| Update all of the orders status                                  |
//+------------------------------------------------------------------+
void UpdateCurrentOrdersOnTicket()
  {
   if(ordersize > 0)
     {
      ArrayResize(orderids, ordersize);
      ArrayResize(orderopenprice, ordersize);
      ArrayResize(orderlot, ordersize);
      ArrayResize(ordersl, ordersize);
      ArrayResize(ordertp, ordersize);
      ArrayResize(ordermsgid, ordersize);
     }

   int orderindex = 0;

// Save the orders to cache
   for(orderindex=0; orderindex<ordersize; orderindex++)
     {
      if(SelectOrderByIndex(orderindex) == false) // MT5 adaptation
         continue;

      orderids[orderindex]       = OrderGetInteger(ORDER_TICKET);
      orderopenprice[orderindex] = OrderGetDouble(ORDER_PRICE_OPEN);
      orderlot[orderindex]       = OrderGetDouble(ORDER_VOLUME_INITIAL);
      ordersl[orderindex]        = OrderGetDouble(ORDER_SL);
      ordertp[orderindex]        = OrderGetDouble(ORDER_TP);
//      ordermsgid[orderindex]     = 0;
     }

// Changed the old orders count as current orders count
   prev_ordersize = ordersize;
  }

//+------------------------------------------------------------------+
//| Push the open order to all of the subscriber                     |
//+------------------------------------------------------------------+
int PushOrderOpen()
  {
   int changed    = 0;
   int orderindex = 0;
   string message="";
   for(orderindex=0; orderindex<ordersize; orderindex++)
     {
      if(SelectOrderByIndex(orderindex) == false) // MT5 adaptation
         continue;

      if(FindOrderInPrevPool((int)OrderGetInteger(ORDER_TICKET)) == false)
        {
         if(GetOrderSymbolAllowed(OrderGetString(ORDER_SYMBOL)) == false)
            continue;

         Print("Order Added:", OrderGetString(ORDER_SYMBOL), ", Size:", ArraySize(orderids), ", OrderId:", OrderGetInteger(ORDER_TICKET));
         if(UseFormat_forCopier == false){
         message =StringFormat("Name: %s\nSymbol: %s\nType: %s\nAction: %s\nPrice: %s\nTime: %s\nLots: %s\nTakeProfit: %s\nStopLoss: %s",mySigalname,
                               OrderGetString(ORDER_SYMBOL),TypeMnem((int)OrderGetInteger(ORDER_TYPE)),"OPEN",
                               DoubleToString(OrderGetDouble(ORDER_PRICE_OPEN),SymbolInfoInteger(OrderGetString(ORDER_SYMBOL),SYMBOL_DIGITS)),
                               TimeToString((datetime)OrderGetInteger(ORDER_TIME_SETUP)),DoubleToString(OrderGetDouble(ORDER_VOLUME_INITIAL), 2),DoubleToString(OrderGetDouble(ORDER_TP), SymbolInfoInteger(OrderGetString(ORDER_SYMBOL),SYMBOL_DIGITS)),DoubleToString(OrderGetDouble(ORDER_SL), SymbolInfoInteger(OrderGetString(ORDER_SYMBOL),SYMBOL_DIGITS)));
                               }
                               
                                if(UseFormat_forCopier == true){
         message =StringFormat(" \nAssetname: %s\nType: %s\nStopLoss: %s\nTakeProfit: %s\nLots: %s\nComment: %s",
                                  OrderGetString(ORDER_SYMBOL),
                                  TypeMnem((int)OrderGetInteger(ORDER_TYPE)),
                                 DoubleToString(OrderGetDouble(ORDER_SL), SymbolInfoInteger(OrderGetString(ORDER_SYMBOL),SYMBOL_DIGITS)),
                                 DoubleToString(OrderGetDouble(ORDER_TP), SymbolInfoInteger(OrderGetString(ORDER_SYMBOL),SYMBOL_DIGITS)),
                                  DoubleToString(OrderGetDouble(ORDER_VOLUME_INITIAL), 2),
                                  mySigalname
                                 );
                                 }

         PushToSubscriber(OrderGetString(ORDER_SYMBOL), message, ordermsgid[orderindex]);

         changed ++;
        }
     }

   return changed;
  }

//+------------------------------------------------------------------+
//| Push the close order to all of the subscriber                    |
//+------------------------------------------------------------------+
int PushOrderClosed()
  {
   int      changed    = 0;
   int      orderindex = 0;
   datetime ctm;
   string message;

   for(orderindex=0; orderindex<prev_ordersize; orderindex++)
     {
      if(OrderSelect(orderids[orderindex]) == false) // MT5 adaptation
         continue;

      ctm = (datetime)OrderGetInteger(ORDER_TIME_DONE);

      if(ctm > 0)
        {
         if(GetOrderSymbolAllowed(OrderGetString(ORDER_SYMBOL)) == false)
            continue;

         Print("Order Closed:", OrderGetString(ORDER_SYMBOL), ", Size:", ArraySize(orderids), ", OrderId:", OrderGetInteger(ORDER_TICKET));
         message =StringFormat("Name: %s\nSymbol: %s\nType: %s\nAction: %s\nPrice: %s\nTime: %s\nLots: %s\nTakeProfit: %s\nStopLoss: %s",mySigalname,
                               OrderGetString(ORDER_SYMBOL),TypeMnem((int)OrderGetInteger(ORDER_TYPE)),"CLOSED",
                               DoubleToString(OrderGetDouble(ORDER_PRICE_CURRENT),SymbolInfoInteger(OrderGetString(ORDER_SYMBOL),SYMBOL_DIGITS)),
                               TimeToString((datetime)OrderGetInteger(ORDER_TIME_DONE)),DoubleToString(OrderGetDouble(ORDER_VOLUME_INITIAL), 2),DoubleToString(OrderGetDouble(ORDER_TP), SymbolInfoInteger(OrderGetString(ORDER_SYMBOL),SYMBOL_DIGITS)),DoubleToString(OrderGetDouble(ORDER_SL), SymbolInfoInteger(OrderGetString(ORDER_SYMBOL),SYMBOL_DIGITS)));
         PushToSubscriber(OrderGetString(ORDER_SYMBOL), message, ordermsgid[orderindex]);

         changed ++;
        }
     }

   return changed;
  }

//+------------------------------------------------------------------+
//| Push the modify order to all of the subscriber                   |
//+------------------------------------------------------------------+
int PushOrderModify()
  {
   int changed    = 0;
   int orderindex = 0;
   string message;
   for(orderindex=0; orderindex<ordersize; orderindex++)
     {
      orderchanged           = false;
      orderpartiallyclosed   = false;
      orderpartiallyclosedid = -1;

      if(SelectOrderByIndex(orderindex) == false) // MT5 adaptation
         continue;

      if(GetOrderSymbolAllowed(OrderGetString(ORDER_SYMBOL)) == false)
         continue;

      if(orderlot[orderindex] != OrderGetDouble(ORDER_VOLUME_INITIAL))
        {
         orderchanged = true;

         string ordercomment = OrderGetString(ORDER_COMMENT);
         int    orderid      = 0;

         // Partially closed a trade
         // Partially closed is a different lots from trade
         if(StringFind(ordercomment, "from #", 0) >= 0)
           {
            if(StringReplace(ordercomment, "from #", "") >= 0)
              {
               orderpartiallyclosed   = true;
               orderpartiallyclosedid = StringToInteger(ordercomment);
              }
           }
        }

      if(ordersl[orderindex] != OrderGetDouble(ORDER_SL))
         orderchanged = true;

      if(ordertp[orderindex] != OrderGetDouble(ORDER_TP))
         orderchanged = true;

      // Temporarily method for recognize modify order or part-closed order
      // Part-close order will close order by a litte lots and re-generate an new order with new order id
      if(orderchanged == true)
        {
         if(orderpartiallyclosed == true)
           {
            Print("Partially Closed:", OrderGetString(ORDER_SYMBOL), ", Size:", ArraySize(orderids), ", OrderId:", OrderGetInteger(ORDER_TICKET), ", Before OrderId: ", orderpartiallyclosedid);
            message =StringFormat("Name: %s\nSymbol: %s\nType: %s\nAction: %s\nPrice: %s\nTime: %s\nLots: %s\nTakeProfit: %s\nStopLoss: %s",mySigalname,
                                  OrderGetString(ORDER_SYMBOL),TypeMnem((int)OrderGetInteger(ORDER_TYPE)),"Partially Closed",
                                  DoubleToString(OrderGetDouble(ORDER_PRICE_OPEN),SymbolInfoInteger(OrderGetString(ORDER_SYMBOL),SYMBOL_DIGITS)),
                                  TimeToString(TimeCurrent()),DoubleToString(OrderGetDouble(ORDER_VOLUME_INITIAL), 2),DoubleToString(OrderGetDouble(ORDER_TP), SymbolInfoInteger(OrderGetString(ORDER_SYMBOL),SYMBOL_DIGITS)),DoubleToString(OrderGetDouble(ORDER_SL), SymbolInfoInteger(OrderGetString(ORDER_SYMBOL),SYMBOL_DIGITS)));
            PushToSubscriber(OrderGetString(ORDER_SYMBOL), message, ordermsgid[orderindex]);
           }
         else
           {
            Print("Order Modify:", OrderGetString(ORDER_SYMBOL), ", Size:", ArraySize(orderids), ", OrderId:", OrderGetInteger(ORDER_TICKET));
            message =StringFormat("Name: %s\nSymbol: %s\nType: %s\nAction: %s\nPrice: %s\nTime: %s\nLots: %s\nTakeProfit: %s\nStopLoss: %s",mySigalname,
                                  OrderGetString(ORDER_SYMBOL),TypeMnem((int)OrderGetInteger(ORDER_TYPE)),"Order Modified",
                                  DoubleToString(OrderGetDouble(ORDER_PRICE_OPEN),SymbolInfoInteger(OrderGetString(ORDER_SYMBOL),SYMBOL_DIGITS)),
                                  TimeToString(TimeCurrent()),DoubleToString(OrderGetDouble(ORDER_VOLUME_INITIAL), 2),DoubleToString(OrderGetDouble(ORDER_TP), SymbolInfoInteger(OrderGetString(ORDER_SYMBOL),SYMBOL_DIGITS)),DoubleToString(OrderGetDouble(ORDER_SL), SymbolInfoInteger(OrderGetString(ORDER_SYMBOL),SYMBOL_DIGITS)));
            PushToSubscriber(OrderGetString(ORDER_SYMBOL), message, ordermsgid[orderindex]);
           }

         changed ++;
        }
     }

   return changed;
  }

//+------------------------------------------------------------------+
//| Push the message                                                  |
//+------------------------------------------------------------------+
long PushToSubscriber(const string symbl,const string message,long reply_to_id=0)
  {
   if(message == "")
      return 0;

   if(MobileNotification)
     {
      SendNotification(message);
     }
   if(EmailNotification)
     {
      SendMail("Order Notification",message);
     }
   long msg_id=0;
   if(AlertonTelegram)
     {
      if(reply_to_id>0)
         msg_id = SendMessageWithDebug(InpChannelName, message, reply_to_id);
      else
         msg_id = SendMessageWithDebug(InpChannelName, message);
     }
     
      if(SendScreenShot)
     {
      if(StringFind(symbl,"null") != -1)
    return 0;
      sendSnapShots(symbl,ScreenShotTimeFrame,message);
     }
     
      if(SendScreenShot == false)
     {
      if(reply_to_id>0)
         msg_id = SendMessageWithDebug(InpChannelName, message, reply_to_id);
      else
         msg_id = SendMessageWithDebug(InpChannelName, message);
     }

   return msg_id;
  }

//+------------------------------------------------------------------+
//| Get the symbol allowd on trading                                 |
//+------------------------------------------------------------------+
bool GetOrderSymbolAllowed(const string symbol)
  {
   bool result = true;

   if(symbolallow_size == 0)
      return result;

// Change result as FALSE when allow list is not empty
   result = false;

   int symbolindex = 0;

   for(symbolindex=0; symbolindex<symbolallow_size; symbolindex++)
     {
      if(local_symbolallow[symbolindex] == "")
         continue;

      if(symbol == local_symbolallow[symbolindex])
        {
         result = true;

         break;
        }
     }

   return result;
  }

//+------------------------------------------------------------------+
//| Find a order by ticket id                                        |
//+------------------------------------------------------------------+
bool FindOrderInPrevPool(const int order_ticketid)
  {
   int orderfound = 0;
   int orderindex = 0;

   if(prev_ordersize == 0)
      return false;

   for(orderindex=0; orderindex<prev_ordersize; orderindex++)
     {
      if(order_ticketid == orderids[orderindex])
         orderfound ++;
     }

   return (orderfound > 0) ? true : false;
  }

//+------------------------------------------------------------------+
//| MT5 Helper Functions                                              |
//+------------------------------------------------------------------+
int GetTotalOrders()
  {
   return OrdersTotal() + PositionsTotal(); // MT5 has both orders and positions
  }

//+------------------------------------------------------------------+
//| Select order by index for MT5                                    |
//+------------------------------------------------------------------+
bool SelectOrderByIndex(int index)
  {
   if(index < OrdersTotal())
     {
      return OrderSelect(OrderGetTicket(index));
     }
   else
     {
      int pos_index = index - OrdersTotal();
      if(pos_index < PositionsTotal())
        {
         return PositionSelectByTicket(PositionGetTicket(pos_index));
        }
     }
   return false;
  }

//+------------------------------------------------------------------+
//| Send screenshots function for MT5                                |
//+------------------------------------------------------------------+
int sendSnapShots(string thesymbol, ENUM_TIMEFRAMES _period, string message)
  {
   int result=0;
   long chart_id=ChartOpen(thesymbol,_period);

   ChartSetInteger(ChartID(),CHART_BRING_TO_TOP,true);

   //--- updates chart
   int wait=60;
   while(--wait>0)
     {
      if(SeriesInfoInteger(thesymbol,_period,SERIES_SYNCHRONIZED))
         break;
      Sleep(500);
     }

   if(_template!= "")
     {
      ChartApplyTemplate(chart_id,_template);
     }
   ChartRedraw(chart_id);
   Sleep(500);

   ChartSetInteger(chart_id,CHART_SHOW_GRID,false);
   ChartSetInteger(chart_id,CHART_SHOW_PERIOD_SEP,false);

   string filename=StringFormat("%s%d.gif",thesymbol,_period);

   if(FileIsExist(filename))
      FileDelete(filename);
   ChartRedraw(chart_id);

   Sleep(100);

   if(ChartScreenShot(chart_id,filename,800,600,ALIGN_RIGHT))
     {
      Sleep(100);

      //--- waitng 30 sec for save screenshot 
      wait=30;
      while(!FileIsExist(filename) && --wait>0)
         Sleep(500);

      //---
      if(FileIsExist(filename))
        {
         string screen_id;
         result=bot.SendPhoto(screen_id,InpChannelName,filename,thesymbol + message);
        }
     }

   ChartClose(chart_id);    
   return result; 
  }

//+------------------------------------------------------------------+
//| Type mnemonic function                                           |
//+------------------------------------------------------------------+
string TypeMnem(int type)
  {
   switch(type)
     {
      case ORDER_TYPE_BUY:
         return("buy");
      case ORDER_TYPE_SELL:
         return("sell");
      case ORDER_TYPE_BUY_LIMIT:
         return("buy limit");
      case ORDER_TYPE_SELL_LIMIT:
         return("sell limit");
      case ORDER_TYPE_BUY_STOP:
         return("buy stop");
      case ORDER_TYPE_SELL_STOP:
         return("sell stop");
      default:
         return("???");
     }
  } 