%{
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <ncurses.h> /* <-- UI integrada */

int yylex(void);
void yyerror(const char *mensaje);
extern FILE *yyin;
extern int yynerrs;

/* Tabla de simbolos */
static struct {
    char nombre[64], firma[33];
    int ambito, tipo, funcion, clase, constante;
} tabla[256];
static int n, actual = -1, errores_sem, errores_lex;

/* Arreglo para guardar los errores y mostrarlos en la UI */
#define MAX_ERRORES 100
static char lista_errores[MAX_ERRORES][256];
static int total_errores = 0;

static void error_sem(int linea, const char *nombre, const char *mensaje)
{
    if (total_errores < MAX_ERRORES) {
        snprintf(lista_errores[total_errores], 256, 
                 "Lin %d: %s: %s", linea, nombre, mensaje);
    }
    ++total_errores;
    ++errores_sem;
}
%}

%locations
%union { char nombre[64]; char lista[33]; int tipo; }
%token CABECERA DEFINE CONST INT DOUBLE RETURN MAIN PRINTF TEXTO
%token ENTERO DECIMAL INVALIDO
%token IF ELSE WHILE
%token EQ NE LT GT LE GE AND OR NOT
%token <nombre> ID
%type <tipo> tipo literal expresion
%type <lista> argumentos argumentos_opt
%left OR
%left AND
%left EQ NE LT GT LE GE
%left '+' '-'
%left '*' '/' '%'
%right NOT
%nonassoc IFX
%nonassoc ELSE

%{
static int declarar(const char *, int, int, int, int, int);
static int resolver(const char *, int, int);
static int llamar(const char *, const char *, int);
static void agregar(char *, int);
static void retorno(int, int);
static int operar(int, char, int, int);
static void verificar_condicion(int, int);
static void dibujar_interfaz(void);
%}

%%

programa:
      preprocesador funciones inicio_main cuerpo
        { dibujar_interfaz(); }
    | preprocesador funciones inicio_main cuerpo error
        { yyerrok; dibujar_interfaz(); }
    ;

preprocesador:
      /* vacio */
    | preprocesador CABECERA
    | preprocesador DEFINE ID literal
        { declarar($3, $4, 0, -1, 3, 1); }
    | preprocesador DEFINE ID literal ';'
        { declarar($3, $4, 0, -1, 3, 1); }
    | preprocesador CONST tipo ID '=' literal ';'
        { declarar($4, $3, 0, -1, 2, 1); }
    ;

inicio_main:
      INT MAIN '(' ')'
        { actual = declarar("main", INT, 1, @2.first_line, 1, 0); }
    ;

funciones:
      /* vacio */
    | funciones funcion
    ;

funcion:
      cabecera '(' parametros_opt ')' cuerpo
        { actual = -1; }
    | cabecera '(' parametros_opt ')' cuerpo error
        { actual = -1; yyerrok; }
    ;

cabecera:
      tipo ID
        { actual = declarar($2, $1, 1, @2.first_line, 1, 0); }
    ;

parametros_opt:
      /* vacio */
    | parametros
    ;

parametros:
      parametro
    | parametros ',' parametro
    ;

parametro:
      tipo ID
        {
            declarar($2, $1, 0, @2.first_line, 0, 0);
            agregar(tabla[actual].firma, $1);
        }
    ;

tipo:
      INT       { $$ = INT; }
    | DOUBLE    { $$ = DOUBLE; }
    ;

cuerpo:
      '{' sentencias RETURN expresion ';' '}'
        { retorno($4, @3.first_line); }
    ;

sentencias:
      /* vacio */
    | sentencias sentencia
    | sentencias error ';'
        { yyerrok; }
    ;

sentencia:
      tipo ID ';'
        { declarar($2, $1, 0, @2.first_line, 0, 0); }
    | tipo ID '=' expresion ';'
        { declarar($2, $1, 0, @2.first_line, 0, 0); }
    | ID '=' expresion ';'
        {
            int i = resolver($1, 0, @1.first_line);
            if (i >= 0 && tabla[i].constante)
                error_sem(@1.first_line, $1, "no se puede modificar la constante/macro");
        }
    | PRINTF '(' TEXTO mas_argumentos ')' ';'
    | IF '(' expresion ')' '{' sentencias '}' %prec IFX
        { verificar_condicion($3, @1.first_line); }
    | IF '(' expresion ')' '{' sentencias '}' ELSE '{' sentencias '}'
        { verificar_condicion($3, @1.first_line); }
    | WHILE '(' expresion ')' '{' sentencias '}'
        { verificar_condicion($3, @1.first_line); }
    ;

argumentos_opt:
      /* vacio */              { $$[0] = 0; }
    | argumentos                { strcpy($$, $1); }
    ;

argumentos:
      expresion                 { $$[0] = 0; agregar($$, $1); }
    | argumentos ',' expresion  { strcpy($$, $1); agregar($$, $3); }
    ;

mas_argumentos:
      /* vacio */
    | mas_argumentos ',' expresion
    ;

literal:
      ENTERO     { $$ = INT; }
    | DECIMAL    { $$ = DOUBLE; }
    ;

expresion:
      literal                    { $$ = $1; }
    | ID
        {
            int i = resolver($1, 0, @1.first_line);
            $$ = i < 0 ? 0 : tabla[i].tipo;
        }
    | ID '(' argumentos_opt ')'
        { $$ = llamar($1, $3, @1.first_line); }
    | '(' expresion ')'          { $$ = $2; }
    | expresion '+' expresion    { $$ = operar($1, '+', $3, @2.first_line); }
    | expresion '-' expresion    { $$ = operar($1, '-', $3, @2.first_line); }
    | expresion '*' expresion    { $$ = operar($1, '*', $3, @2.first_line); }
    | expresion '/' expresion    { $$ = operar($1, '/', $3, @2.first_line); }
    | expresion '%' expresion    { $$ = operar($1, '%', $3, @2.first_line); }
    | expresion EQ expresion     { $$ = operar($1, '=', $3, @2.first_line); }
    | expresion NE expresion     { $$ = operar($1, '!', $3, @2.first_line); }
    | expresion LT expresion     { $$ = operar($1, '<', $3, @2.first_line); }
    | expresion GT expresion     { $$ = operar($1, '>', $3, @2.first_line); }
    | expresion LE expresion     { $$ = operar($1, 'l', $3, @2.first_line); }
    | expresion GE expresion     { $$ = operar($1, 'g', $3, @2.first_line); }
    | expresion AND expresion    { $$ = operar($1, '&', $3, @2.first_line); }
    | expresion OR expresion     { $$ = operar($1, '|', $3, @2.first_line); }
    | NOT expresion              { $$ = INT; }
    ;

%%

static int declarar(const char *nombre, int tipo, int funcion, int linea, int clase, int constante)
{
    for (int i = 0; i < n; ++i)
        if (tabla[i].ambito == actual && !strcmp(tabla[i].nombre, nombre)) {
            if (clase == 3) error_sem(linea, nombre, "macro ya definida");
            else error_sem(linea, nombre, "declaracion duplicada");
            return i;
        }
    if (n == 256) { fputs("Tabla llena.\n", stderr); exit(2); }
    strcpy(tabla[n].nombre, nombre);
    tabla[n].tipo = tipo;
    tabla[n].funcion = funcion;
    tabla[n].ambito = actual;
    tabla[n].clase = clase;
    tabla[n].constante = constante;
    tabla[n].firma[0] = 0;
    return n++;
}

static int resolver(const char *nombre, int funcion, int linea)
{
    for (int i = n - 1; i >= 0; --i)
        if ((tabla[i].ambito == actual || tabla[i].ambito == -1) && !strcmp(tabla[i].nombre, nombre)) {
            if (tabla[i].funcion == funcion) return i;
            error_sem(linea, nombre, "uso incorrecto como dato o funcion");
            return -1;
        }
    error_sem(linea, nombre, "variable no declarada en el ambito actual");
    return -1;
}

static void agregar(char *lista, int tipo)
{
    size_t pos = strlen(lista);
    if (pos == 32) { fputs("Maximo: 32 parametros.\n", stderr); exit(2); }
    lista[pos] = tipo == INT ? 'i' : tipo == DOUBLE ? 'd' : '?';
    lista[pos + 1] = 0;
}

static int llamar(const char *nombre, const char *args, int linea)
{
    int i = resolver(nombre, 1, linea);
    if (i < 0) return 0;
    const char *firma = tabla[i].firma;
    if (strlen(firma) != strlen(args)) {
        char buf[256];
        snprintf(buf, 256, "la funcion '%s' espera %zu argumento(s), pero recibio %zu", nombre, strlen(firma), strlen(args));
        error_sem(linea, nombre, buf);
        return 0;
    }
    for (int k = 0; args[k]; ++k)
        if (args[k] == 'd' && firma[k] == 'i') {
            char buf[256];
            snprintf(buf, 256, "tipo incompatible en argumento %d de '%s' (se esperaba 'int', se recibio 'double')", k + 1, nombre);
            error_sem(linea, nombre, buf);
            return 0;
        }
    return tabla[i].tipo;
}

static void retorno(int tipo, int linea)
{
    if (tabla[actual].tipo == INT && tipo == DOUBLE)
        error_sem(linea, tabla[actual].nombre, "return double en una funcion int");
}

static void verificar_condicion(int tipo, int linea)
{
    if (tipo == 0) return;
    if (tipo != INT && tipo != DOUBLE)
        error_sem(linea, "condicion", "la condicion no es de tipo numerico");
}

static int operar(int a, char op, int b, int linea)
{
    int t = 0;
    if (a && b) {
        if (op == '%' && (a != INT || b != INT)) {
            error_sem(linea, "%", "requiere dos enteros");
        } else {
            if (op == '=' || op == '!' || op == '<' || op == '>' || op == 'l' || op == 'g' || op == '&' || op == '|')
                t = INT;
            else
                t = (a == DOUBLE || b == DOUBLE) ? DOUBLE : INT;
        }
    }
    return t;
}

/* INTERFAZ CON NCURSES */
static void dibujar_interfaz(void)
{
    initscr();
    cbreak();
    noecho();
    keypad(stdscr, TRUE);
    curs_set(0);
    refresh(); /* Forzar refresco inicial */

    if (has_colors()) {
        start_color();
        init_pair(1, COLOR_CYAN, COLOR_BLACK);
        init_pair(2, COLOR_GREEN, COLOR_BLACK);
        init_pair(3, COLOR_RED, COLOR_BLACK);
        init_pair(4, COLOR_WHITE, COLOR_BLACK);
    }

    int max_y, max_x;
    getmaxyx(stdscr, max_y, max_x);

    /* Adaptación a terminales pequeñas */
    int alto_tabla = (max_y > 24) ? (max_y * 0.6) : (max_y / 2);
    int alto_errores = max_y - alto_tabla;

    /* --- PANEL SUPERIOR: TABLA --- */
    WINDOW *win_tabla = newwin(alto_tabla, max_x, 0, 0);
    if (win_tabla) {
        box(win_tabla, 0, 0);
        wattron(win_tabla, COLOR_PAIR(1) | A_BOLD);
        mvwprintw(win_tabla, 0, 2, " TABLA DE SIMBOLOS ");
        wattroff(win_tabla, COLOR_PAIR(1) | A_BOLD);

        mvwprintw(win_tabla, 2, 2, "%-15s | %-12s | %-6s | %-6s | %-5s | %-5s", 
                  "Nombre", "Clase", "Tipo", "Ambito", "Aridad", "Const");
        mvwprintw(win_tabla, 3, 2, "----------------|--------------|--------|--------|-------|------");

        int y = 4;
        for (int i = 0; i < n; ++i) {
            if (y >= alto_tabla - 1) break;
            const char *clase =
                tabla[i].clase == 0 ? "variable" :
                tabla[i].clase == 1 ? "funcion" :
                tabla[i].clase == 2 ? "constante" : "macro";
            const char *tipo =
                tabla[i].tipo == INT ? "int" :
                tabla[i].tipo == DOUBLE ? "double" : "?";
            char amb[16];
            if (tabla[i].ambito == -1) strcpy(amb, "global");
            else snprintf(amb, sizeof amb, "fn#%d", tabla[i].ambito);
            
            mvwprintw(win_tabla, y++, 2, "%-15s | %-12s | %-6s | %-6s | %-5zu | %-5s",
                     tabla[i].nombre, clase, tipo, amb,
                     tabla[i].funcion ? strlen(tabla[i].firma) : 0,
                     tabla[i].constante ? "si" : "no");
        }
        wrefresh(win_tabla);
    }

    /* PANEL INFERIOR: ERRORES */
    WINDOW *win_errores = newwin(alto_errores, max_x, alto_tabla, 0);
    if (win_errores) {
        box(win_errores, 0, 0);
        wattron(win_errores, COLOR_PAIR(1) | A_BOLD);
        mvwprintw(win_errores, 0, 2, " ERRORES Y RESUMEN ");
        wattroff(win_errores, COLOR_PAIR(1) | A_BOLD);

        int ye = 2;
        if (total_errores == 0 && yynerrs == 0) {
            wattron(win_errores, COLOR_PAIR(2) | A_BOLD);
            mvwprintw(win_errores, ye++, 2, ">>> COMPILACION EXITOSA. Sin errores. <<<");
            wattroff(win_errores, COLOR_PAIR(2) | A_BOLD);
        } else {
            wattron(win_errores, COLOR_PAIR(3));
            mvwprintw(win_errores, ye++, 2, ">>> SE ENCONTRARON ERRORES <<<");
            wattroff(win_errores, COLOR_PAIR(3));
            
            ye++;
            int limite_mostrar = (total_errores < MAX_ERRORES) ? total_errores : MAX_ERRORES;
            for (int i = 0; i < limite_mostrar; ++i) {
                if (ye >= alto_errores - 3) break;
                mvwprintw(win_errores, ye++, 2, "- %s", lista_errores[i]);
            }
        }

        int y_final = alto_errores - 3;
        if (y_final > ye) {
            mvwprintw(win_errores, y_final, 2, "Resumen -> Lexicos: %d | Sintacticos: %d | Semanticos: %d", 
                      errores_lex, yynerrs, errores_sem);
            wattron(win_errores, A_DIM);
            mvwprintw(win_errores, y_final + 1, 2, "Presiona cualquier tecla para salir...");
            wattroff(win_errores, A_DIM);
        }
        wrefresh(win_errores);
    }

    getch();
    if (win_tabla) delwin(win_tabla);
    if (win_errores) delwin(win_errores);
    endwin();
}

void yyerror(const char *mensaje)
{
    (void)mensaje;
    fprintf(stderr, "Error sintactico en linea %d.\n", yylloc.first_line);
}

int main(int argc, char **argv)
{
    if (argc != 2) { fprintf(stderr, "Uso: %s prueba.c\n", argv[0]); return 1; }
    yyin = fopen(argv[1], "r");
    if (!yyin) { perror(argv[1]); return 1; }
    
    int fallo = yyparse();
    fclose(yyin);
    
    return fallo || errores_sem;
}