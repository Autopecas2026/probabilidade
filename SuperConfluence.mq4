//+------------------------------------------------------------------+
//|                                            SuperConfluence.mq4   |
//|                  Super Indicador de Confluência Multifatorial    |
//|                       Voltado para Opções Binárias - Forex       |
//+------------------------------------------------------------------+
#property copyright "Projeto Probabilidade - Quant Team"
#property version   "1.00"
#property strict
#property indicator_chart_window
#property indicator_buffers 2
#property indicator_plots   2

//--- Buffers de plotagem (setas de Compra/Venda)
#property indicator_label1  "Buy Signal"
#property indicator_type1   DRAW_ARROW
#property indicator_color1  clrLime
#property indicator_width1  2

#property indicator_label2  "Sell Signal"
#property indicator_type2   DRAW_ARROW
#property indicator_color2  clrRed
#property indicator_width2  2

//+------------------------------------------------------------------+
//| INPUTS - Parâmetros editáveis                                    |
//+------------------------------------------------------------------+

//--- Configuração geral
input string  __Geral__              = "===== CONFIGURAÇÃO GERAL =====";
input int     MinConfluencias        = 3;        // Mín. confluências (Mód. 2-5) p/ validar sinal do Módulo 1
input bool    AlertaSonoro           = true;     // Alerta sonoro ao gerar sinal
input bool    AlertaPush             = false;    // Notificação push para celular
input bool    MostrarPainel          = true;     // Exibir painel de status no gráfico

//--- Módulo 1: Padrões dinâmicos
input string  __Modulo1__            = "===== MÓDULO 1: PADRÕES DINÂMICOS =====";
input int     LookbackMinutos        = 120;      // Janela de análise (em minutos) - 2 horas padrão
input int     TamanhoPadraoMin       = 3;        // Tamanho mínimo da sequência (ex: 3 vermelhas)
input int     TamanhoPadraoMax       = 5;        // Tamanho máximo da sequência
input int     RepeticoesMinimas      = 2;        // Repetições mín. do padrão p/ ser "Ativo"

//--- Módulo 2: Suporte e Resistência
input string  __Modulo2__            = "===== MÓDULO 2: SUPORTE/RESISTÊNCIA =====";
input int     PeriodoFractal         = 5;        // Período para detectar topos/fundos
input int     ZonasMaximas           = 5;        // Quantidade de zonas S/R a manter
input double  ToleranciaPipsZona     = 5.0;      // Tolerância em pips p/ considerar "teste de zona"

//--- Módulo 3: MHI / Três Marias
input string  __Modulo3__            = "===== MÓDULO 3: MHI / TRÊS MARIAS =====";
input int     BlocosMHI              = 5;        // Tamanho do bloco MHI (padrão clássico = 5)
input bool    UsarTresMarias         = true;     // Validar com Three Soldiers / Three Crows

//--- Módulo 4: Sazonalidade temporal
input string  __Modulo4__            = "===== MÓDULO 4: SAZONALIDADE =====";
input int     DiasHistorico          = 3;        // Dias úteis a comparar (mesmo horário)

//--- Módulo 5: Filtros adicionais
input string  __Modulo5__            = "===== MÓDULO 5: FILTROS INTELIGENTES =====";
input int     PeriodoATR             = 14;       // Período do ATR
input double  MultiplicadorATR       = 1.0;      // Volatilidade mín. = média * mult
input int     PeriodoRSI             = 7;        // RSI curto prazo (típico p/ binárias)
input double  RSISobrevendido        = 30.0;     // Limite de sobrevenda
input double  RSISobrecomprado       = 70.0;     // Limite de sobrecompra
input bool    UsarFiltroEMA200       = true;     // Filtro master EMA 200
input int     PeriodoEMAMaster       = 200;      // Período da EMA master

//--- Resultado / Placar
input string  __Resultado__          = "===== RESULTADO / PLACAR =====";
input bool    AvaliarResultados      = true;     // Avaliar Win/Loss no fechamento da vela de entrada
input bool    MarcarVelasResultado   = true;     // Marca vela de entrada com seta verde (win) / vermelha (loss)
input color   CorWin                 = clrLime;  // Cor do marcador de vitória
input color   CorLoss                = clrRed;   // Cor do marcador de derrota
input int     DiasPlacarMostrar      = 3;        // Dias passados a mostrar no placar (além de hoje)

//--- Visual
input string  __Visual__             = "===== VISUAL =====";
input bool    PlotarZonasSR          = true;     // Desenhar linhas de Suporte/Resistência no gráfico
input color   CorSuporte             = clrDodgerBlue;
input color   CorResistencia         = clrOrangeRed;
input int     EstiloLinhaSR          = STYLE_DOT;  // Estilo das linhas S/R
input int     LarguraLinhaSR         = 1;
input color   CorPainelFundo         = clrBlack;
input color   CorPainelTexto         = clrWhite;
input color   CorPainelOK            = clrLime;
input color   CorPainelFalha         = clrTomato;
input int     TamanhoFontePainel     = 13;       // Tamanho da fonte do painel
input int     LarguraPainel          = 380;      // Largura do painel (px)
input int     AlturaPainel           = 400;      // Altura do painel (px)
input int     EspacamentoLinhas      = 26;       // Distância vertical entre linhas (px)
input string  PrefixoObjetos         = "SCONF_"; // Prefixo de todos os objetos no gráfico

//+------------------------------------------------------------------+
//| Buffers e variáveis globais                                      |
//+------------------------------------------------------------------+
double BufferBuy[];   // Setas de compra
double BufferSell[];  // Setas de venda

//--- Estrutura para guardar zonas S/R
struct ZonaSR
{
   double preco;
   datetime tempo;
   bool    ehResistencia;   // true = resistência, false = suporte
};
ZonaSR zonas[];

//--- Estrutura para guardar padrão ativo do Módulo 1
struct PadraoAtivo
{
   int    tamanho;          // Quantidade de velas da sequência base (ex: 3)
   int    corBase;          // 0 = vermelha, 1 = verde
   int    corGatilho;       // Cor da vela "quebra" do padrão
   int    repeticoes;       // Quantas vezes apareceu na janela
   bool   valido;
};
PadraoAtivo padraoAtual;

//--- Sinal aguardando avaliação (entrada já efetuada, esperando close da vela)
struct SinalPendente
{
   datetime entryCandleTime;   // Open time da vela onde a entrada acontece
   int      direcao;           // 1 = buy, -1 = sell
};
SinalPendente pendentes[];

//--- Placar Win/Loss agrupado por dia
struct PlacarDia
{
   datetime dia;     // Início do dia (00:00 server time)
   int      wins;
   int      losses;
};
PlacarDia placar[];

//--- Cache de cálculo
datetime ultimoBarTime     = 0;
int      ultimoSinal       = 0;     // 1 = buy, -1 = sell, 0 = nenhum
datetime ultimoEntradaTime = 0;     // Open time da vela do último sinal disparado
datetime ultimoExpiryTime  = 0;     // Close time previsto da vela do último sinal
int      ultimoResultado   = 0;     // 0 = pendente, 1 = win, -1 = loss

//+------------------------------------------------------------------+
//| OnInit - Inicialização                                           |
//+------------------------------------------------------------------+
int OnInit()
{
   //--- Mapear buffers
   SetIndexBuffer(0, BufferBuy);
   SetIndexBuffer(1, BufferSell);

   //--- Setas: 233 = up arrow, 234 = down arrow (Wingdings)
   PlotIndexSetInteger(0, PLOT_ARROW, 233);
   PlotIndexSetInteger(1, PLOT_ARROW, 234);

   //--- Valor "vazio" do buffer (não plota)
   PlotIndexSetDouble(0, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   PlotIndexSetDouble(1, PLOT_EMPTY_VALUE, EMPTY_VALUE);

   //--- Nome curto exibido no canto do gráfico
   IndicatorShortName("SuperConfluência v1.0");

   //--- Inicializa estrutura
   ArrayResize(zonas, 0);
   padraoAtual.valido = false;

   //--- Cria painel se ativado
   if(MostrarPainel)
      CriarPainel();

   //--- Reconstrói placar a partir dos marcadores que ainda existem no gráfico
   //    (mantém histórico de Win/Loss entre recargas do indicador)
   if(AvaliarResultados)
      ReconstruirPlacar();

   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| OnDeinit - Limpeza ao remover indicador                          |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   //--- Remove TODOS os objetos criados pelo indicador
   ObjectsDeleteAll(0, PrefixoObjetos);
   Comment("");
}

//+------------------------------------------------------------------+
//| OnCalculate - Loop principal                                     |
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
   //--- Garante dados suficientes para EMA 200, ATR, etc.
   if(rates_total < PeriodoEMAMaster + 50)
      return(0);

   //--- Determina índice da última vela FECHADA (índice 1 em séries reverse-indexed)
   //    Em MQL4 os arrays time[],open[]... vêm em ordem cronológica (0 = mais antigo).
   //    Vamos trabalhar com o índice "shift" estilo iClose() para clareza.
   int barAtual = rates_total - 1;       // vela atual (em formação)
   int barFechada = rates_total - 2;     // última vela fechada

   //--- Limpa buffers apenas da barra recente (otimização)
   int inicio = (prev_calculated == 0) ? 0 : prev_calculated - 1;
   for(int i = inicio; i < rates_total; i++)
   {
      BufferBuy[i]  = EMPTY_VALUE;
      BufferSell[i] = EMPTY_VALUE;
   }

   //--- Só processa em fechamento de nova barra (evita ruído tick a tick)
   if(time[barAtual] == ultimoBarTime)
   {
      if(MostrarPainel) AtualizarPainel();
      return(rates_total);
   }
   ultimoBarTime = time[barAtual];

   //--- Nova vela abriu = vela anterior fechou: avalia Win/Loss dos sinais pendentes
   if(AvaliarResultados) AvaliarSinaisPendentes();

   //==================================================================
   //  PIPELINE DE ANÁLISE - executa todos os módulos
   //==================================================================

   //--- MÓDULO 1: Identifica padrão ativo e checa se está se formando
   int direcaoModulo1 = 0;       // 1 = buy, -1 = sell, 0 = sem sinal
   string motivoModulo1 = "";
   AnalisaModulo1(direcaoModulo1, motivoModulo1);

   //--- Se Módulo 1 não disparou, não há sinal possível
   if(direcaoModulo1 == 0)
   {
      if(MostrarPainel) AtualizarPainel();
      return(rates_total);
   }

   //==================================================================
   //  MÓDULOS 2-5: Confluências (cada um vale 1 ponto)
   //==================================================================
   int  pontuacao = 0;
   string motivos = "M1:" + motivoModulo1;

   //--- Módulo 2: Suporte/Resistência
   if(AnalisaModulo2(direcaoModulo1))
   {
      pontuacao++;
      motivos += " | S/R";
   }

   //--- Módulo 3: MHI / Três Marias
   string motivoM3 = "";
   if(AnalisaModulo3(direcaoModulo1, motivoM3))
   {
      pontuacao++;
      motivos += " | " + motivoM3;
   }

   //--- Módulo 4: Sazonalidade
   if(AnalisaModulo4(direcaoModulo1))
   {
      pontuacao++;
      motivos += " | Sazonal";
   }

   //--- Módulo 5: Filtros (cada filtro válido conta como 1)
   string motivoM5 = "";
   int pontosM5 = AnalisaModulo5(direcaoModulo1, motivoM5);
   pontuacao += pontosM5;
   if(pontosM5 > 0) motivos += " | " + motivoM5;

   //==================================================================
   //  DECISÃO FINAL: precisa atingir o mínimo de confluências
   //==================================================================
   if(pontuacao >= MinConfluencias)
   {
      DispararSinal(direcaoModulo1, motivos, barFechada,
                    high[barFechada], low[barFechada],
                    time[barFechada], time[barAtual]);
   }

   if(MostrarPainel) AtualizarPainel();
   return(rates_total);
}

//+------------------------------------------------------------------+
//|  MÓDULO 1: Reconhecimento Dinâmico de Padrões                    |
//|  Escaneia velas das últimas N minutos buscando sequências de     |
//|  cores que se repetem (ex: "3 vermelhas seguidas de 1 verde")    |
//|  Se uma sequência base começa novamente, prepara entrada para a  |
//|  vela "gatilho" (a quebra do padrão).                            |
//+------------------------------------------------------------------+
void AnalisaModulo1(int &direcao, string &motivo)
{
   direcao = 0;
   motivo = "";

   //--- Quantas velas representam o lookback no timeframe atual
   int barsLookback = (LookbackMinutos * 60) / PeriodMinutosTF();
   if(barsLookback < 10) barsLookback = 10;

   //--- Coleta as cores das últimas N velas FECHADAS (1 = última fechada)
   //    cor[i]: 0 = vermelha (close < open), 1 = verde (close > open), -1 = doji
   int cores[];
   ArrayResize(cores, barsLookback);
   for(int i = 0; i < barsLookback; i++)
   {
      double o = iOpen(NULL, 0, i + 1);
      double c = iClose(NULL, 0, i + 1);
      if(c > o) cores[i] = 1;
      else if(c < o) cores[i] = 0;
      else cores[i] = -1;
   }

   //--- Procura o padrão mais frequente: "N velas iguais + 1 vela oposta"
   //    Para cada tamanho possível (TamanhoPadraoMin..Max) e cada cor base,
   //    contamos repetições na janela.
   PadraoAtivo melhor;
   melhor.repeticoes = 0;
   melhor.valido = false;

   for(int tam = TamanhoPadraoMin; tam <= TamanhoPadraoMax; tam++)
   {
      for(int corBase = 0; corBase <= 1; corBase++)
      {
         int corGatilho = 1 - corBase;
         int reps = ContarPadrao(cores, tam, corBase, corGatilho);
         if(reps >= RepeticoesMinimas && reps > melhor.repeticoes)
         {
            melhor.tamanho     = tam;
            melhor.corBase     = corBase;
            melhor.corGatilho  = corGatilho;
            melhor.repeticoes  = reps;
            melhor.valido      = true;
         }
      }
   }

   padraoAtual = melhor;
   if(!melhor.valido) return;

   //--- Verifica se o padrão está se FORMANDO agora (últimas "tam" velas
   //    fechadas todas da cor base = a próxima vela seria o gatilho)
   bool formando = true;
   for(int i = 0; i < melhor.tamanho; i++)
   {
      if(cores[i] != melhor.corBase) { formando = false; break; }
   }
   if(!formando) return;

   //--- O sinal é na DIREÇÃO da cor de gatilho:
   //    se base = vermelha → gatilho verde → sinal de COMPRA
   //    se base = verde    → gatilho vermelha → sinal de VENDA
   direcao = (melhor.corGatilho == 1) ? 1 : -1;
   motivo = StringFormat("Padrão %dx%s rep=%d",
                         melhor.tamanho,
                         (melhor.corBase == 0 ? "Red" : "Green"),
                         melhor.repeticoes);
}

//+------------------------------------------------------------------+
//| Auxiliar: conta quantas vezes um padrão "tam x corBase + 1 x     |
//| corGatilho" aparece no array de cores                            |
//+------------------------------------------------------------------+
int ContarPadrao(const int &cores[], int tam, int corBase, int corGatilho)
{
   int total = ArraySize(cores);
   int reps = 0;
   //--- Andamos no array; cores[0] = mais recente fechada, [N-1] = mais antiga
   //    Procuramos: gatilho em [i], seguido por tam velas de base em [i+1..i+tam]
   for(int i = 0; i + tam < total; i++)
   {
      if(cores[i] != corGatilho) continue;
      bool ok = true;
      for(int j = 1; j <= tam; j++)
      {
         if(cores[i + j] != corBase) { ok = false; break; }
      }
      if(ok) reps++;
   }
   return reps;
}

//+------------------------------------------------------------------+
//|  MÓDULO 2: Suporte e Resistência (Price Action)                  |
//|  Calcula topos/fundos via fractais e valida se a vela atual está |
//|  testando uma dessas zonas.                                      |
//+------------------------------------------------------------------+
bool AnalisaModulo2(int direcao)
{
   //--- Atualiza zonas (recalcula a cada chamada — barato em escalas curtas)
   AtualizaZonasSR();
   if(ArraySize(zonas) == 0) return false;

   double precoAtual = (direcao == 1) ? iLow(NULL, 0, 1) : iHigh(NULL, 0, 1);
   double tolerancia = ToleranciaPipsZona * Point * PipMultiplier();

   for(int i = 0; i < ArraySize(zonas); i++)
   {
      ZonaSR z = zonas[i];
      double dist = MathAbs(precoAtual - z.preco);
      if(dist > tolerancia) continue;

      //--- Compra válida tocando suporte (pullback) OU rompendo resistência
      if(direcao == 1 && (!z.ehResistencia || iClose(NULL,0,1) > z.preco))
         return true;
      //--- Venda válida tocando resistência OU rompendo suporte para baixo
      if(direcao == -1 && (z.ehResistencia || iClose(NULL,0,1) < z.preco))
         return true;
   }
   return false;
}

//+------------------------------------------------------------------+
//| Atualiza array de zonas usando fractais                          |
//+------------------------------------------------------------------+
void AtualizaZonasSR()
{
   ArrayResize(zonas, 0);
   int p = PeriodoFractal;
   int total = iBars(NULL, 0);
   if(total < p * 4) return;

   //--- Varre da vela mais recente para trás procurando topos/fundos locais
   for(int i = p + 1; i < MathMin(total - p, 200); i++)
   {
      bool eTopo = true, eFundo = true;
      double hi = iHigh(NULL, 0, i);
      double lo = iLow(NULL, 0, i);
      for(int k = 1; k <= p; k++)
      {
         if(iHigh(NULL,0,i-k) >= hi || iHigh(NULL,0,i+k) >= hi) eTopo = false;
         if(iLow(NULL,0,i-k)  <= lo || iLow(NULL,0,i+k)  <= lo) eFundo = false;
         if(!eTopo && !eFundo) break;
      }

      if(eTopo)  AdicionaZona(hi, iTime(NULL,0,i), true);
      if(eFundo) AdicionaZona(lo, iTime(NULL,0,i), false);

      if(ArraySize(zonas) >= ZonasMaximas * 2) break;
   }

   //--- Atualiza desenho das linhas S/R no gráfico
   if(PlotarZonasSR) PlotarLinhasSR();
}

//+------------------------------------------------------------------+
//| Desenha as zonas S/R como linhas horizontais no gráfico          |
//+------------------------------------------------------------------+
void PlotarLinhasSR()
{
   //--- Remove linhas S/R antigas antes de redesenhar
   string pref = PrefixoObjetos + "SR_";
   for(int i = ObjectsTotal(ChartID(), -1, -1) - 1; i >= 0; i--)
   {
      string n = ObjectName(ChartID(), i, -1, -1);
      if(StringFind(n, pref) == 0) ObjectDelete(ChartID(), n);
   }

   //--- Cria uma HLINE para cada zona ativa
   for(int i = 0; i < ArraySize(zonas); i++)
   {
      string nome = pref + IntegerToString(i);
      color cor = zonas[i].ehResistencia ? CorResistencia : CorSuporte;
      if(ObjectCreate(0, nome, OBJ_HLINE, 0, 0, zonas[i].preco))
      {
         ObjectSetInteger(0, nome, OBJPROP_COLOR, cor);
         ObjectSetInteger(0, nome, OBJPROP_STYLE, EstiloLinhaSR);
         ObjectSetInteger(0, nome, OBJPROP_WIDTH, LarguraLinhaSR);
         ObjectSetInteger(0, nome, OBJPROP_BACK, true);
         ObjectSetInteger(0, nome, OBJPROP_SELECTABLE, false);
         ObjectSetInteger(0, nome, OBJPROP_HIDDEN, true);
         ObjectSetString(0, nome, OBJPROP_TOOLTIP,
                         (zonas[i].ehResistencia ? "Resistência " : "Suporte ") +
                         DoubleToString(zonas[i].preco, Digits));
      }
   }
}

void AdicionaZona(double preco, datetime t, bool resistencia)
{
   int n = ArraySize(zonas);
   ArrayResize(zonas, n + 1);
   zonas[n].preco = preco;
   zonas[n].tempo = t;
   zonas[n].ehResistencia = resistencia;
}

//+------------------------------------------------------------------+
//|  MÓDULO 3: MHI / MHI2 / MHI3 / Três Marias                       |
//|  - MHI clássico: nas últimas 5 velas, a "minoria" de cor sinaliza|
//|    a direção da próxima entrada (reversão à média).              |
//|  - Três Soldados/Corvos: 3 velas fortes na mesma direção (a favor|
//|    da tendência) reforçam continuação.                           |
//+------------------------------------------------------------------+
bool AnalisaModulo3(int direcao, string &motivo)
{
   motivo = "";
   bool ok = false;

   //--- MHI: conta verdes vs vermelhas no bloco
   int verdes = 0, vermelhas = 0;
   for(int i = 1; i <= BlocosMHI; i++)
   {
      double o = iOpen(NULL, 0, i);
      double c = iClose(NULL, 0, i);
      if(c > o) verdes++;
      else if(c < o) vermelhas++;
   }

   //--- A minoria sinaliza a entrada (reversão estatística)
   //    Compra = minoria de verdes (ou seja, próxima vela tende a ser verde)
   if(direcao == 1 && verdes < vermelhas)
   {
      motivo = "MHI";
      ok = true;
   }
   else if(direcao == -1 && vermelhas < verdes)
   {
      motivo = "MHI";
      ok = true;
   }

   //--- Três Marias (a favor da tendência)
   if(UsarTresMarias)
   {
      bool tresVerdes    = (CorVela(1) == 1 && CorVela(2) == 1 && CorVela(3) == 1);
      bool tresVermelhas = (CorVela(1) == 0 && CorVela(2) == 0 && CorVela(3) == 0);
      if(direcao == 1 && tresVerdes)
      {
         motivo = (motivo == "" ? "3Soldados" : motivo + "+3Sold");
         ok = true;
      }
      if(direcao == -1 && tresVermelhas)
      {
         motivo = (motivo == "" ? "3Corvos" : motivo + "+3Corv");
         ok = true;
      }
   }
   return ok;
}

//+------------------------------------------------------------------+
//|  MÓDULO 4: Sazonalidade Temporal                                 |
//|  Olha o MESMO horário nos últimos N dias úteis. Se todas as velas|
//|  fecharam da mesma cor, aumenta a probabilidade de reversão.     |
//+------------------------------------------------------------------+
bool AnalisaModulo4(int direcao)
{
   datetime tAgora = iTime(NULL, 0, 1);
   MqlDateTime dt;
   TimeToStruct(tAgora, dt);

   int diasChecados = 0;
   int corContagem[2] = {0, 0};   // [0]=vermelhas [1]=verdes

   //--- Anda para trás dia a dia até completar DiasHistorico dias úteis
   for(int dias = 1; dias <= 10 && diasChecados < DiasHistorico; dias++)
   {
      datetime alvo = tAgora - dias * 86400;
      MqlDateTime dtAlvo;
      TimeToStruct(alvo, dtAlvo);
      //--- Pula fim de semana
      if(dtAlvo.day_of_week == 0 || dtAlvo.day_of_week == 6) continue;

      //--- Localiza a barra mais próxima desse instante
      int shift = iBarShift(NULL, 0, alvo, false);
      if(shift < 0) continue;

      double o = iOpen(NULL, 0, shift);
      double c = iClose(NULL, 0, shift);
      if(c > o)      corContagem[1]++;
      else if(c < o) corContagem[0]++;
      diasChecados++;
   }

   if(diasChecados < DiasHistorico) return false;

   //--- Se TODOS os dias fecharam da mesma cor, é sinal de reversão
   //    Compra (verde) válida quando histórico = todas vermelhas, e vice-versa
   if(direcao ==  1 && corContagem[0] == DiasHistorico) return true;
   if(direcao == -1 && corContagem[1] == DiasHistorico) return true;

   return false;
}

//+------------------------------------------------------------------+
//|  MÓDULO 5: Filtros Inteligentes (ATR + RSI + EMA200)             |
//|  Cada filtro válido devolve 1 ponto. Total possível = 3.         |
//+------------------------------------------------------------------+
int AnalisaModulo5(int direcao, string &motivo)
{
   int pontos = 0;
   motivo = "";

   //--- ATR: volatilidade atual > média
   double atrAtual = iATR(NULL, 0, PeriodoATR, 1);
   double atrMedia = 0;
   for(int i = 1; i <= PeriodoATR; i++)
      atrMedia += iATR(NULL, 0, PeriodoATR, i);
   atrMedia /= PeriodoATR;
   if(atrAtual >= atrMedia * MultiplicadorATR)
   {
      pontos++;
      motivo += "ATR";
   }

   //--- RSI: confirma exaustão na direção oposta
   double rsi = iRSI(NULL, 0, PeriodoRSI, PRICE_CLOSE, 1);
   if(direcao == 1 && rsi < RSISobrevendido)
   {
      pontos++;
      motivo += (motivo=="" ? "" : "+") + "RSI<" + DoubleToString(RSISobrevendido,0);
   }
   else if(direcao == -1 && rsi > RSISobrecomprado)
   {
      pontos++;
      motivo += (motivo=="" ? "" : "+") + "RSI>" + DoubleToString(RSISobrecomprado,0);
   }

   //--- EMA 200: filtro master de tendência (se ativado)
   if(UsarFiltroEMA200)
   {
      double ema = iMA(NULL, 0, PeriodoEMAMaster, 0, MODE_EMA, PRICE_CLOSE, 1);
      double preco = iClose(NULL, 0, 1);
      bool alinhado = (direcao == 1 && preco > ema) || (direcao == -1 && preco < ema);
      if(alinhado)
      {
         pontos++;
         motivo += (motivo=="" ? "" : "+") + "EMA200";
      }
      else
      {
         //--- Filtro master invalida tudo se não alinhado
         return 0;
      }
   }
   return pontos;
}

//+------------------------------------------------------------------+
//|  Disparo do sinal: plota seta + label + alerta                   |
//|  t        = open time da vela do SINAL (a fechada)               |
//|  tEntrada = open time da vela de ENTRADA (a próxima a fechar)    |
//+------------------------------------------------------------------+
void DispararSinal(int direcao, string motivos, int shift,
                   double hi, double lo, datetime t, datetime tEntrada)
{
   //--- Evita re-disparar o mesmo sinal na mesma barra
   if(ultimoSinal == direcao && ultimoEntradaTime == tEntrada) return;
   ultimoSinal       = direcao;
   ultimoEntradaTime = tEntrada;
   ultimoExpiryTime  = tEntrada + Period() * 60;
   ultimoResultado   = 0;   // reseta — próxima avaliação preencherá

   double offset = 10.0 * Point * PipMultiplier();

   if(direcao == 1)
      BufferBuy[shift] = lo - offset;
   else
      BufferSell[shift] = hi + offset;

   //--- Label com motivo da entrada
   string nomeLabel = PrefixoObjetos + "LBL_" + IntegerToString((int)t);
   double precoLabel = (direcao == 1) ? lo - offset * 2 : hi + offset * 2;
   if(ObjectCreate(0, nomeLabel, OBJ_TEXT, 0, t, precoLabel))
   {
      ObjectSetString(0, nomeLabel, OBJPROP_TEXT, motivos);
      ObjectSetInteger(0, nomeLabel, OBJPROP_COLOR,
                       (direcao == 1) ? clrLime : clrRed);
      ObjectSetInteger(0, nomeLabel, OBJPROP_FONTSIZE, 8);
   }

   //--- Registra como sinal pendente (será avaliado quando vela de entrada fechar)
   if(AvaliarResultados)
   {
      int n = ArraySize(pendentes);
      ArrayResize(pendentes, n + 1);
      pendentes[n].entryCandleTime = tEntrada;
      pendentes[n].direcao         = direcao;
   }

   //--- Alertas
   string txt = StringFormat("[%s %s] %s vela %s -> fim %s | %s",
                             Symbol(),
                             EnumToString((ENUM_TIMEFRAMES)Period()),
                             (direcao == 1 ? "BUY" : "SELL"),
                             TimeToString(tEntrada, TIME_MINUTES),
                             TimeToString(tEntrada + Period()*60, TIME_MINUTES),
                             motivos);
   if(AlertaSonoro) Alert(txt);
   if(AlertaPush)   SendNotification(txt);
}

//+------------------------------------------------------------------+
//| PAINEL VISUAL — exibe status de cada módulo no canto do gráfico  |
//+------------------------------------------------------------------+
void CriarPainel()
{
   string nome = PrefixoObjetos + "PNL_BG";
   if(ObjectFind(0, nome) < 0)
      ObjectCreate(0, nome, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, nome, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, nome, OBJPROP_XDISTANCE, 10);
   ObjectSetInteger(0, nome, OBJPROP_YDISTANCE, 20);
   ObjectSetInteger(0, nome, OBJPROP_XSIZE, LarguraPainel);
   ObjectSetInteger(0, nome, OBJPROP_YSIZE, AlturaPainel);
   ObjectSetInteger(0, nome, OBJPROP_BGCOLOR, CorPainelFundo);
   ObjectSetInteger(0, nome, OBJPROP_BORDER_TYPE, BORDER_FLAT);
   ObjectSetInteger(0, nome, OBJPROP_COLOR, CorPainelTexto);
   ObjectSetInteger(0, nome, OBJPROP_BACK, false);

   //--- Linhas: módulos + último/próx + placar (HOJE + DiasPlacarMostrar dias)
   string linhasFixas[] = {"TIT", "M1", "M2", "M3", "M4", "M5",
                           "ULT", "PROX", "HOJE"};
   string nomesLinhas[];
   ArrayResize(nomesLinhas, ArraySize(linhasFixas) + DiasPlacarMostrar + 1);
   for(int i = 0; i < ArraySize(linhasFixas); i++)
      nomesLinhas[i] = linhasFixas[i];
   for(int d = 0; d < DiasPlacarMostrar; d++)
      nomesLinhas[ArraySize(linhasFixas) + d] = "DIA" + IntegerToString(d + 1);
   nomesLinhas[ArraySize(nomesLinhas) - 1] = "HORA";

   for(int i = 0; i < ArraySize(nomesLinhas); i++)
   {
      string n = PrefixoObjetos + "PNL_" + nomesLinhas[i];
      if(ObjectFind(0, n) < 0)
         ObjectCreate(0, n, OBJ_LABEL, 0, 0, 0);
      ObjectSetInteger(0, n, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, n, OBJPROP_XDISTANCE, 20);
      ObjectSetInteger(0, n, OBJPROP_YDISTANCE, 28 + i * EspacamentoLinhas);
      ObjectSetInteger(0, n, OBJPROP_FONTSIZE, TamanhoFontePainel);
      ObjectSetString(0, n, OBJPROP_FONT, "Consolas");
      ObjectSetInteger(0, n, OBJPROP_COLOR, CorPainelTexto);
   }

   ObjectSetString(0, PrefixoObjetos + "PNL_TIT", OBJPROP_TEXT,
                   "═ SuperConfluência ═");
}

//+------------------------------------------------------------------+
//| Atualiza valores no painel                                       |
//+------------------------------------------------------------------+
void AtualizarPainel()
{
   string sM1 = padraoAtual.valido
                ? StringFormat("%dx%s rep=%d",
                               padraoAtual.tamanho,
                               (padraoAtual.corBase == 0 ? "Red" : "Green"),
                               padraoAtual.repeticoes)
                : "—";

   //--- Filtros para feedback visual
   double atrAtual = iATR(NULL, 0, PeriodoATR, 1);
   double atrMedia = 0;
   for(int i = 1; i <= PeriodoATR; i++) atrMedia += iATR(NULL, 0, PeriodoATR, i);
   atrMedia /= PeriodoATR;
   bool atrOk = atrAtual >= atrMedia * MultiplicadorATR;

   double rsi = iRSI(NULL, 0, PeriodoRSI, PRICE_CLOSE, 1);

   double ema = iMA(NULL, 0, PeriodoEMAMaster, 0, MODE_EMA, PRICE_CLOSE, 1);
   double preco = iClose(NULL, 0, 1);

   //--- Linhas dos módulos
   AtualizaLinhaPainel("M1", "M1 Padrão : " + sM1, padraoAtual.valido);
   AtualizaLinhaPainel("M2", "M2 S/R    : " + IntegerToString(ArraySize(zonas)) + " zonas",
                       ArraySize(zonas) > 0);
   AtualizaLinhaPainel("M3", "M3 MHI    : " + (CorVela(1)==1 ? "G" : "R") +
                              "/" + (CorVela(2)==1 ? "G" : "R") +
                              "/" + (CorVela(3)==1 ? "G" : "R"), true);
   AtualizaLinhaPainel("M4", "M4 Sazon. : " + IntegerToString(DiasHistorico) + " dias", true);
   AtualizaLinhaPainel("M5",
                       StringFormat("M5: ATR=%.5f RSI=%.1f %s",
                                    atrAtual, rsi,
                                    (preco > ema ? "↑EMA" : "↓EMA")),
                       atrOk);

   //--- Último sinal: direção + horário entrada→fim, cor reflete resultado
   string ultTxt;
   color  ultCor;
   if(ultimoSinal == 0)
   {
      ultTxt = "Últ.   : —";
      ultCor = CorPainelTexto;
   }
   else
   {
      string marcador = (ultimoResultado == 1 ? " WIN"  :
                         ultimoResultado == -1 ? " LOSS" : " ...");
      ultTxt = StringFormat("Últ.   : %s %s→%s%s",
                            (ultimoSinal == 1 ? "BUY " : "SELL"),
                            TimeToString(ultimoEntradaTime, TIME_MINUTES),
                            TimeToString(ultimoExpiryTime,  TIME_MINUTES),
                            marcador);
      ultCor = (ultimoResultado == 1)  ? CorPainelOK :
               (ultimoResultado == -1) ? CorPainelFalha : CorPainelTexto;
   }
   AtualizaLinhaCor("ULT", ultTxt, ultCor);

   //--- Próxima entrada (sinal pendente que ainda não foi avaliado)
   AtualizaLinhaCor("PROX", ProximaEntradaTexto(),
                    ArraySize(pendentes) > 0 ? CorPainelOK : CorPainelTexto);

   //--- Placar do dia atual
   datetime hoje = DataInicioDia(TimeCurrent());
   AtualizaLinhaPlacar("HOJE", hoje, "Hoje");

   //--- Placar dos N dias anteriores
   for(int d = 1; d <= DiasPlacarMostrar; d++)
   {
      datetime diaPassado = hoje - d * 86400;
      AtualizaLinhaPlacar("DIA" + IntegerToString(d), diaPassado,
                          FormatarDataCurta(diaPassado));
   }

   AtualizaLinhaCor("HORA",
                    "Hora   : " + TimeToString(TimeCurrent(), TIME_MINUTES|TIME_SECONDS),
                    CorPainelTexto);
}

void AtualizaLinhaPainel(string id, string texto, bool ok)
{
   string n = PrefixoObjetos + "PNL_" + id;
   ObjectSetString(0, n, OBJPROP_TEXT, texto);
   ObjectSetInteger(0, n, OBJPROP_COLOR, ok ? CorPainelOK : CorPainelFalha);
}

void AtualizaLinhaCor(string id, string texto, color cor)
{
   string n = PrefixoObjetos + "PNL_" + id;
   ObjectSetString(0, n, OBJPROP_TEXT, texto);
   ObjectSetInteger(0, n, OBJPROP_COLOR, cor);
}

void AtualizaLinhaPlacar(string id, datetime dia, string rotulo)
{
   int wins = 0, losses = 0;
   for(int i = 0; i < ArraySize(placar); i++)
   {
      if(placar[i].dia == dia)
      {
         wins   = placar[i].wins;
         losses = placar[i].losses;
         break;
      }
   }
   //--- Pad o rótulo para alinhar visualmente (fonte monoespaçada Consolas)
   string label = rotulo;
   while(StringLen(label) < 6) label = label + " ";

   string txt;
   color  cor;
   int    total = wins + losses;
   if(total == 0)
   {
      txt = label + ": —";
      cor = CorPainelTexto;
   }
   else
   {
      int pct = (int)MathRound(100.0 * (double)wins / (double)total);
      txt = StringFormat("%s: %dW / %dL  (%d%%)", label, wins, losses, pct);
      cor = (pct >= 60) ? CorPainelOK :
            (pct <  50) ? CorPainelFalha : CorPainelTexto;
   }
   AtualizaLinhaCor(id, txt, cor);
}

string ProximaEntradaTexto()
{
   int n = ArraySize(pendentes);
   if(n == 0) return "Próx.  : —";
   //--- mostra o pendente mais recente
   datetime tEntrada = pendentes[n-1].entryCandleTime;
   datetime tFim     = tEntrada + Period() * 60;
   int      dir      = pendentes[n-1].direcao;
   return StringFormat("Próx.  : %s %s→%s",
                       (dir == 1 ? "BUY " : "SELL"),
                       TimeToString(tEntrada, TIME_MINUTES),
                       TimeToString(tFim,     TIME_MINUTES));
}

//+------------------------------------------------------------------+
//| AVALIAÇÃO DE WIN/LOSS                                            |
//+------------------------------------------------------------------+

//--- Percorre sinais pendentes e avalia os que já tiveram a vela de
//    entrada fechada. Atualiza placar e desenha marcador no gráfico.
void AvaliarSinaisPendentes()
{
   for(int i = ArraySize(pendentes) - 1; i >= 0; i--)
   {
      datetime tEntrada = pendentes[i].entryCandleTime;
      int shift = iBarShift(NULL, 0, tEntrada, true);
      if(shift < 1) continue;     // -1 (não achou) ou 0 (ainda formando)

      double oC = iOpen(NULL,  0, shift);
      double cC = iClose(NULL, 0, shift);
      double hC = iHigh(NULL,  0, shift);
      double lC = iLow(NULL,   0, shift);
      int    dir = pendentes[i].direcao;

      //--- Resultado: BUY ganha se vela fechou verde; SELL ganha se vermelha.
      //    Doji (close == open) = LOSS (operação não ganhou na direção apostada).
      bool win = (dir == 1)  ? (cC > oC) :
                 (dir == -1) ? (cC < oC) : false;

      RegistrarResultado(tEntrada, win);
      if(MarcarVelasResultado)
         MarcarVela(tEntrada, dir, win, hC, lC);

      //--- Atualiza referência do "último sinal" se for o mesmo
      if(tEntrada == ultimoEntradaTime)
         ultimoResultado = win ? 1 : -1;

      RemoverPendente(i);
   }
}

void RemoverPendente(int idx)
{
   int n = ArraySize(pendentes);
   if(idx < 0 || idx >= n) return;
   for(int i = idx; i < n - 1; i++)
      pendentes[i] = pendentes[i + 1];
   ArrayResize(pendentes, n - 1);
}

//--- Incrementa o contador do dia (cria entrada se ainda não existir)
void RegistrarResultado(datetime tEntrada, bool win)
{
   datetime dia = DataInicioDia(tEntrada);
   int idx = -1;
   for(int i = 0; i < ArraySize(placar); i++)
   {
      if(placar[i].dia == dia) { idx = i; break; }
   }
   if(idx < 0)
   {
      idx = ArraySize(placar);
      ArrayResize(placar, idx + 1);
      placar[idx].dia    = dia;
      placar[idx].wins   = 0;
      placar[idx].losses = 0;
   }
   if(win) placar[idx].wins++;
   else    placar[idx].losses++;
}

//--- Desenha seta colorida (✓ = win, ✗ = loss) sobre a vela de entrada
void MarcarVela(datetime t, int dir, bool win, double hi, double lo)
{
   string nome = PrefixoObjetos + "RES_" + IntegerToString((int)t);
   double offset = 15.0 * Point * PipMultiplier();
   //--- BUY: marcador abaixo da vela; SELL: acima
   double precoMarc = (dir == 1) ? lo - offset : hi + offset;

   if(ObjectFind(0, nome) < 0)
      ObjectCreate(0, nome, OBJ_ARROW, 0, t, precoMarc);
   //--- 251 = ✔ (check), 252 = ✘ (X) — Wingdings
   ObjectSetInteger(0, nome, OBJPROP_ARROWCODE, win ? 251 : 252);
   ObjectSetInteger(0, nome, OBJPROP_COLOR,     win ? CorWin : CorLoss);
   ObjectSetInteger(0, nome, OBJPROP_WIDTH,     3);
   ObjectSetInteger(0, nome, OBJPROP_BACK,      false);
   ObjectSetInteger(0, nome, OBJPROP_HIDDEN,    true);
   ObjectMove(0, nome, 0, t, precoMarc);
}

//--- Recompõe placar varrendo marcadores que sobraram no gráfico:
//    permite manter histórico Win/Loss através de recargas do indicador.
void ReconstruirPlacar()
{
   ArrayResize(placar, 0);
   string pref   = PrefixoObjetos + "RES_";
   int    prefLn = StringLen(pref);
   int    total  = ObjectsTotal(0);
   for(int i = 0; i < total; i++)
   {
      string n = ObjectName(0, i);
      if(StringFind(n, pref) != 0) continue;
      string strT = StringSubstr(n, prefLn);
      datetime t  = (datetime)StringToInteger(strT);
      if(t == 0) continue;
      color cor   = (color)ObjectGetInteger(0, n, OBJPROP_COLOR);
      bool  win   = (cor == CorWin);
      RegistrarResultado(t, win);
   }
}

//+------------------------------------------------------------------+
//| HELPERS                                                          |
//+------------------------------------------------------------------+

//--- Retorna 00:00 do dia (server time) que contém t
datetime DataInicioDia(datetime t)
{
   MqlDateTime mdt;
   TimeToStruct(t, mdt);
   mdt.hour = 0; mdt.min = 0; mdt.sec = 0;
   return StructToTime(mdt);
}

//--- Formata "DD/MM" a partir de um datetime
string FormatarDataCurta(datetime t)
{
   MqlDateTime mdt;
   TimeToStruct(t, mdt);
   return StringFormat("%02d/%02d", mdt.day, mdt.mon);
}

//--- Cor da vela em determinado shift (1 = última fechada)
int CorVela(int shift)
{
   double o = iOpen(NULL, 0, shift);
   double c = iClose(NULL, 0, shift);
   if(c > o) return 1;
   if(c < o) return 0;
   return -1;
}

//--- Multiplicador para converter Point em "pip humano" (5/3 dígitos)
double PipMultiplier()
{
   return (Digits == 3 || Digits == 5) ? 10.0 : 1.0;
}

//--- Minutos do timeframe corrente
int PeriodMinutosTF()
{
   int p = Period();
   //--- Period() já retorna em minutos para M1..H4; H4=240, D1=1440
   return p;
}
//+------------------------------------------------------------------+
