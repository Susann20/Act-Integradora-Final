#ifndef INTERFAZ_H
#define INTERFAZ_H

/* Estructura de la tabla de símbolos (movida aquí para compartirla) */
struct Simbolo {
    char nombre[64], firma[33];
    int ambito, tipo, funcion, clase, constante;
};

/* Variables globales compartidas */
extern struct Simbolo tabla[256];
extern int n, errores_sem, errores_lex;

/* Funciones de la interfaz */
void registrar_error_semantico(int linea, const char *nombre, const char *mensaje);
void dibujar_interfaz(int yynerrs); /* Recibe los errores sintácticos de Bison */

#endif