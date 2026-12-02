%{
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "interfaz.h" /* <-- Aquí conectamos con la interfaz */

int yylex(void);
void yyerror(const char *mensaje);
extern FILE *yyin;
extern int yynerrs;

/* Definimos las variables globales que declaramos como extern en interfaz.h */
struct Simbolo tabla[256];
int n, actual = -1, errores_sem = 0, errores_lex = 0;

static void error_sem(int linea, const char *nombre, const char *mensaje)
{
    registrar_error_semantico(linea, nombre, mensaje); /* <-- Delegado a interfaz.c */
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
%}

%%

programa:
      preprocesador funciones inicio_main cuerpo
        { dibujar_interfaz(yynerrs); } /* <-- Llamada a la interfaz */
    | preprocesador funciones inicio_main cuerpo error
        { yyerrok; dibujar_interfaz(yynerrs); }
    ;

/* ... (El resto de tu gramática queda EXACTAMENTE igual) ... */
/* (Omito la gramática aquí para no hacer el texto eterno, pero no cambia nada) */

%%

/* ... (Las funciones declarar, resolver, etc. quedan igual) ... */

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