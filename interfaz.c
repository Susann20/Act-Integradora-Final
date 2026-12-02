#include <stdio.h>
#include <string.h>
#include <ncurses.h>
#include "interfaz.h"

#define MAX_ERRORES 100
static char lista_errores[MAX_ERRORES][256];
static int total_errores = 0;

/* Función que el parser llamará cuando ocurra un error */
void registrar_error_semantico(int linea, const char *nombre, const char *mensaje) {
    if (total_errores < MAX_ERRORES) {
        snprintf(lista_errores[total_errores], 256, 
                 "Lin %d: %s: %s", linea, nombre, mensaje);
    }
    ++total_errores;
    ++errores_sem;
}

/* Función que dibuja la pantalla final */
void dibujar_interfaz(int yynerrs) {
    initscr();
    cbreak();
    noecho();
    keypad(stdscr, TRUE);
    curs_set(0);

    if (has_colors()) {
        start_color();
        init_pair(1, COLOR_CYAN, COLOR_BLACK);
        init_pair(2, COLOR_GREEN, COLOR_BLACK);
        init_pair(3, COLOR_RED, COLOR_BLACK);
        init_pair(4, COLOR_WHITE, COLOR_BLACK);
    }

    int max_y, max_x;
    getmaxyx(stdscr, max_y, max_x);

    /* --- PANEL SUPERIOR: TABLA --- */
    WINDOW *win_tabla = newwin(max_y * 0.6, max_x, 0, 0);
    box(win_tabla, 0, 0);
    wattron(win_tabla, COLOR_PAIR(1) | A_BOLD);
    mvwprintw(win_tabla, 0, 2, " TABLA DE SIMBOLOS ");
    wattroff(win_tabla, COLOR_PAIR(1) | A_BOLD);

    mvwprintw(win_tabla, 2, 2, "%-18s | %-16s | %-8s | %-8s | %-6s | %-5s", 
              "Nombre", "Clase", "Tipo", "Ambito", "Aridad", "Const");
    mvwprintw(win_tabla, 3, 2, "-------------------|------------------|----------|----------|--------|------");

    int y = 4;
    for (int i = 0; i < n; ++i) {
        const char *clase =
            tabla[i].clase == 0 ? "variable/param" :
            tabla[i].clase == 1 ? "funcion" :
            tabla[i].clase == 2 ? "constante" : "macro";
        const char *tipo =
            tabla[i].tipo == 0 ? "int" : /* Asumiendo que 0 es INT en tu parser, ajústalo si es necesario */
            tabla[i].tipo == 1 ? "double" : "?";
        char amb[16];
        if (tabla[i].ambito == -1) strcpy(amb, "global");
        else snprintf(amb, sizeof amb, "fn#%d", tabla[i].ambito);
        
        mvwprintw(win_tabla, y++, 2, "%-18s | %-16s | %-8s | %-8s | %-6zu | %-5s",
                 tabla[i].nombre, clase, tipo, amb,
                 tabla[i].funcion ? strlen(tabla[i].firma) : 0,
                 tabla[i].constante ? "si" : "no");
    }
    wrefresh(win_tabla);

    /* --- PANEL INFERIOR: ERRORES --- */
    WINDOW *win_errores = newwin(max_y - (max_y * 0.6), max_x, max_y * 0.6, 0);
    box(win_errores, 0, 0);
    wattron(win_errores, COLOR_PAIR(1) | A_BOLD);
    mvwprintw(win_errores, 0, 2, " ERRORES DETECTADOS Y RESUMEN ");
    wattroff(win_errores, COLOR_PAIR(1) | A_BOLD);

    int ye = 2;
    if (total_errores == 0 && yynerrs == 0) {
        wattron(win_errores, COLOR_PAIR(2) | A_BOLD);
        mvwprintw(win_errores, ye++, 3, ">>> COMPILACION EXITOSA. No se encontraron errores. <<<");
        wattroff(win_errores, COLOR_PAIR(2) | A_BOLD);
    } else {
        wattron(win_errores, COLOR_PAIR(3));
        mvwprintw(win_errores, ye++, 3, ">>> SE ENCONTRARON ERRORES <<<");
        wattroff(win_errores, COLOR_PAIR(3));
        
        ye++;
        int limite_mostrar = (total_errores < MAX_ERRORES) ? total_errores : MAX_ERRORES;
        for (int i = 0; i < limite_mostrar; ++i) {
            if (ye >= max_y - 5) break;
            mvwprintw(win_errores, ye++, 3, "- %s", lista_errores[i]);
        }
    }

    int y_final = max_y - (max_y * 0.6) - 3;
    mvwprintw(win_errores, y_final, 2, "Resumen -> Lexicos: %d | Sintacticos: %d | Semanticos: %d", 
              errores_lex, yynerrs, errores_sem);
    
    wattron(win_errores, A_DIM);
    mvwprintw(win_errores, y_final + 1, 2, "Presiona cualquier tecla para salir...");
    wattroff(win_errores, A_DIM);
    
    wrefresh(win_errores);
    getch();

    delwin(win_tabla);
    delwin(win_errores);
    endwin();
}