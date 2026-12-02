%{
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <ncurses.h>  /* <-- Librería para la interfaz */

int yylex(void);
void yyerror(const char *mensaje);
extern FILE *yyin;
extern int yynerrs;

static struct {
    char nombre[64], firma[33];
    int ambito, tipo, funcion, clase, constante;
} tabla[256];
static int n, actual = -1, errores_sem, errores_lex;

static void error_sem(int linea, const char *nombre, const char *mensaje)
{
    /* Guardamos los errores en un archivo temporal o simplemente 
       los dejamos salir por stderr antes de que ncurses tome el control */
    fprintf(stderr, "Error semantico en linea %d: %s: %s.\n", linea, nombre, mensaje);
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
static void imprimir_tabla_ncurses(void);
%}

%%

/* ... (Toda tu gramática se mantiene EXACTAMENTE igual hasta el final) ... */

programa:
      preprocesador funciones inicio_main cuerpo
        { imprimir_tabla_ncurses(); }
    | preprocesador funciones inicio_main cuerpo error
        { yyerrok; imprimir_tabla_ncurses(); }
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
                error_sem(@1.first_line, $1,
                          "no se puede modificar la constante/macro");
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

/* ... (Las funciones declarar, resolver, llamar, etc. se mantienen igual) ... */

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
        fprintf(stderr, "Error semantico en linea %d: la funcion '%s' espera %zu argumento(s), pero recibio %zu.\n", linea, nombre, strlen(firma), strlen(args));
        ++errores_sem;
        return 0;
    }
    for (int k = 0; args[k]; ++k)
        if (args[k] == 'd' && firma[k] == 'i') {
            fprintf(stderr, "Error semantico en linea %d: tipo incompatible en argumento %d de '%s' (se esperaba 'int', se recibio 'double').\n", linea, k + 1, nombre);
            ++errores_sem;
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
            fprintf(stderr, "Error semantico en linea %d: %% requiere dos enteros.\n", linea);
            ++errores_sem;
        } else {
            if (op == '=' || op == '!' || op == '<' || op == '>' || op == 'l' || op == 'g' || op == '&' || op == '|')
                t = INT;
            else
                t = (a == DOUBLE || b == DOUBLE) ? DOUBLE : INT;
        }
    }
    return t;
}

/* =========================================================
   NUEVA FUNCIÓN CON INTERFAZ NCURSES
   ========================================================= */
static void imprimir_tabla_ncurses(void)
{
    initscr();              /* Inicializa la pantalla de ncurses */
    cbreak();               /* Desactiva el buffer de línea (teclas inmediatas) */
    noecho();               /* No muestra lo que el usuario teclea */
    keypad(stdscr, TRUE);   /* Habilita teclas especiales */
    curs_set(0);            /* Oculta el cursor */

    /* Verifica si la terminal soporta colores */
    if (has_colors()) {
        start_color();
        init_pair(1, COLOR_CYAN, COLOR_BLACK);   /* Encabezados */
        init_pair(2, COLOR_GREEN, COLOR_BLACK);  /* Sin errores */
        init_pair(3, COLOR_RED, COLOR_BLACK);    /* Con errores */
        init_pair(4, COLOR_YELLOW, COLOR_BLACK); /* Advertencias/Info */
    }

    clear();
    int y = 1;
    int x = 2;

    /* Título */
    attron(A_BOLD | COLOR_PAIR(1));
    mvprintw(y++, x, "========================================================");
    mvprintw(y++, x, "               SLIMC COMPILER - RESULTADOS              ");
    mvprintw(y++, x, "========================================================");
    attroff(A_BOLD | COLOR_PAIR(1));
    y++;

    /* Encabezados de la tabla */
    attron(A_UNDERLINE | A_BOLD);
    mvprintw(y++, x, "%-20s %-14s %-8s %-8s %-8s %-8s", 
             "Nombre", "Clase", "Tipo", "Ambito", "Aridad", "Const");
    attroff(A_UNDERLINE | A_BOLD);
    y++;

    /* Filas de la tabla */
    for (int i = 0; i < n; ++i) {
        const char *clase =
            tabla[i].clase == 0 ? "variable/param" :
            tabla[i].clase == 1 ? "funcion" :
            tabla[i].clase == 2 ? "constante" : "macro";
        const char *tipo =
            tabla[i].tipo == INT ? "int" :
            tabla[i].tipo == DOUBLE ? "double" : "?";
        char amb[16];
        if (tabla[i].ambito == -1) strcpy(amb, "global");
        else snprintf(amb, sizeof amb, "fn#%d", tabla[i].ambito);
        
        mvprintw(y++, x, "%-20s %-14s %-8s %-8s %-8zu %-8s",
                 tabla[i].nombre, clase, tipo, amb,
                 tabla[i].funcion ? strlen(tabla[i].firma) : 0,
                 tabla[i].constante ? "si" : "no");
    }
    y++;

    /* Resumen de errores */
    mvprintw(y++, x, "--------------------------------------------------------");
    attron(COLOR_PAIR(4));
    mvprintw(y++, x, " Resumen del Analisis:");
    attroff(COLOR_PAIR(4));

    mvprintw(y++, x, "   Errores lexicos:     %d", errores_lex);
    mvprintw(y++, x, "   Errores sintacticos: %d", yynerrs);
    
    if (errores_sem == 0 && yynerrs == 0) {
        attron(COLOR_PAIR(2) | A_BOLD);
        mvprintw(y++, x, "   Errores semanticos:  %d  <- PROGRAMA VALIDO", errores_sem);
        attroff(COLOR_PAIR(2) | A_BOLD);
    } else {
        attron(COLOR_PAIR(3) | A_BOLD);
        mvprintw(y++, x, "   Errores semanticos:  %d  <- REVISAR CODIGO", errores_sem);
        attroff(COLOR_PAIR(3) | A_BOLD);
    }

    /* Instrucción para salir */
    y += 2;
    attron(A_DIM);
    mvprintw(y, x, "Presiona cualquier tecla para salir...");
    attroff(A_DIM);

    refresh();      /* Vuelca todo a la pantalla real */
    getch();        /* Espera a que el usuario presione una tecla */
    endwin();       /* Restaura la terminal al estado original */
}

void yyerror(const char *mensaje)
{
    (void)mensaje;
    /* Imprimimos a stderr porque ncurses aún no ha arrancado aquí */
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