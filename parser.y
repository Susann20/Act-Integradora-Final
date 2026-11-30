%{
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

int yylex(void);
void yyerror(const char *mensaje);
extern FILE *yyin;
extern int yynerrs;   /* contador de errores sintacticos de Bison */

/* Tabla de simbolos:
   ambito = -1  -> global
   ambito >= 0  -> indice de la funcion propietaria
   clase: 0 = variable/parametro, 1 = funcion, 2 = constante, 3 = macro
   firma: "ii", "id", etc. (solo funciones)
   constante: 1 si es const o #define                                   */
static struct {
    char nombre[64], firma[33];
    int ambito, tipo, funcion, clase, constante;
} tabla[256];
static int n, actual = -1, errores_sem, errores_lex;
static int errores_sin;   /* se actualiza al final desde yynerrs */

static void error_sem(int linea, const char *nombre, const char *mensaje)
{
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
static void imprimir_tabla(void);
%}

%%

programa:
      preprocesador funciones inicio_main cuerpo
        { imprimir_tabla(); }
    | preprocesador funciones inicio_main cuerpo error
        { yyerrok; imprimir_tabla(); }
    ;

preprocesador:
      /* vacio */
    | preprocesador CABECERA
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

variable:
      tipo ID
        { declarar($2, $1, 0, @2.first_line, 0, 0); }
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
      variable ';'
    | variable '=' expresion ';'
        {
            int i = resolver($1, 0, @1.first_line);
            if (i >= 0 && tabla[i].constante)
                error_sem(@1.first_line, $1,
                          "no se puede modificar la constante/macro");
        }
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
    | error ';'
        { yyerrok; }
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
    | NOT expresion              { $$ = operar($2, '!', $2, @1.first_line); }
    ;

%%

static int declarar(const char *nombre, int tipo, int funcion, int linea,
                    int clase, int constante)
{
    for (int i = 0; i < n; ++i)
        if (tabla[i].ambito == actual && !strcmp(tabla[i].nombre, nombre)) {
            if (clase == 3)
                error_sem(linea, nombre, "macro ya definida");
            else
                error_sem(linea, nombre, "declaracion duplicada");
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
        if ((tabla[i].ambito == actual || tabla[i].ambito == -1)
            && !strcmp(tabla[i].nombre, nombre)) {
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
        fprintf(stderr,
            "Error semantico en linea %d: la funcion '%s' espera %zu argumento(s), pero recibio %zu.\n",
            linea, nombre, strlen(firma), strlen(args));
        ++errores_sem;
        return 0;
    }
    for (int k = 0; args[k]; ++k)
        if (args[k] == 'd' && firma[k] == 'i') {
            fprintf(stderr,
                "Error semantico en linea %d: tipo incompatible en argumento %d de '%s' (se esperaba 'int', se recibio 'double').\n",
                linea, k + 1, nombre);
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
    if (tipo != INT && tipo != DOUBLE)
        error_sem(linea, "condicion", "la condicion no es de tipo numerico");
}

/* Cero significa tipo invalido: evita repetir un error de un operando. */
static int operar(int a, char op, int b, int linea)
{
    int t = 0;
    if (a && b) {
        if (op == '%' && (a != INT || b != INT)) {
            fprintf(stderr, "Error semantico en linea %d: %% requiere dos enteros.\n", linea);
            ++errores_sem;
        } else if ((op == '!' || op == '&' || op == '|' ||
                    op == '=' || op == '<' || op == '>' ||
                    op == 'l' || op == 'g') && 0) {
            /* operadores relacionales/logicos: resultado int (logico) */
            t = INT;
        } else {
            /* Relacionales y logicos devuelven int; aritmeticos conservan tipo */
            if (op == '=' || op == '!' || op == '<' || op == '>' ||
                op == 'l' || op == 'g' || op == '&' || op == '|')
                t = INT;
            else
                t = (a == DOUBLE || b == DOUBLE) ? DOUBLE : INT;
        }
    }
    return t;
}

static void imprimir_tabla(void)
{
    printf("\n=== TABLA DE SIMBOLOS ===\n");
    printf("%-20s %-12s %-8s %-6s %-8s %-8s\n",
           "Nombre", "Clase", "Tipo", "Ambito", "Aridad", "Const");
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
        printf("%-20s %-12s %-8s %-6s %-8zu %-8s\n",
               tabla[i].nombre, clase, tipo, amb,
               tabla[i].funcion ? strlen(tabla[i].firma) : 0,
               tabla[i].constante ? "si" : "no");
    }
    printf("Errores lexicos: %d\n", errores_lex);
    printf("Errores sintacticos: %d\n", yynerrs);
    printf("Errores semanticos: %d\n", errores_sem);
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