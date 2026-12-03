# Documentación Técnica - SlimC Analyzer

Este documento detalla la arquitectura, el funcionamiento interno y las decisiones de diseño tomadas para la implementación del front-end del compilador **SlimC**. El proyecto se divide en dos fases principales: el análisis léxico (Flex) y el análisis sintáctico/semántico (Bison), finalizando con una interfaz gráfica en terminal (ncurses).

---

## 1. Análisis Léxico (`lexer.l`)

El archivo `lexer.l` utiliza la herramienta **Flex** para tokenizar el código fuente. Su función es leer el archivo `.c` carácter por carácter y agruparlos en unidades significativas (tokens) que el parser pueda entender.

### 1.1. Configuración Inicial
*   `%option noyywrap noinput nounput yylineno`: Configura el comportamiento de Flex. `yylineno` es crucial porque activa el conteo automático de líneas, lo que permite reportar errores semánticos y sintácticos con el número de línea exacto.
*   `YY_USER_ACTION`: Esta macro se ejecuta antes de cada acción. Asigna el número de línea actual (`yylineno`) a la ubicación del token (`yylloc.first_line`), sincronizando Flex con Bison para el rastreo de errores.

### 1.2. Expresiones Regulares (Definiciones)
Se definen patrones para identificadores (`ID`), números enteros (`D`), notación científica (`EXP`) y números reales (`REAL`).

### 1.3. Reglas de Tokenización
*   **Directivas:** `#include` (capturando cualquier librería `<...>`), `#define` y la palabra reservada `const`.
*   **Palabras Clave:** `int`, `double`, `return`, `main`, `printf`, `if`, `else`, `while`.
*   **Operadores:** Se reconocen operadores relacionales (`==`, `!=`, `<`, `>`, `<=`, `>=`) y lógicos (`&&`, `||`, `!`). El orden de las reglas asegura que Flex reconozca primero los operadores de dos caracteres (ej. `<=`) antes que los de uno solo (`<`).
*   **Literales:** Se capturan enteros (`ENTERO`), flotantes (`DECIMAL`) y cadenas de texto (`TEXTO`). Para los identificadores, se copia el valor real en `yylval.nombre` para que Bison pueda usarlo en la tabla de símbolos.
*   **Comentarios:** Se ignoran los comentarios de una línea (`//`) y multilínea (`/* ... */`) sin afectar el conteo de líneas.

---

## 2. Análisis Sintáctico y Semántico (`parser.y`)

El archivo `parser.y` utiliza **Bison** para validar la estructura del programa (sintaxis) y realizar las comprobaciones lógicas (semántica). 

### 2.1. Tabla de Símbolos
Se implementó una estructura global `tabla[256]` que actúa como la tabla de símbolos del compilador. Cada entrada almacena:
*   `nombre`: El identificador.
*   `tipo`: `INT` o `DOUBLE`.
*   `ambito`: `-1` para variables globales, o el índice de la función actual para variables locales.
*   `funcion`: Bandera que indica si el símbolo es una función (1) o una variable (0).
*   `clase`: 0 (variable), 1 (función), 2 (constante), 3 (macro).
*   `firma`: Para funciones, guarda una cadena con los tipos de sus parámetros (ej. `"ii"` significa dos enteros).
*   `constante`: Bandera que indica si el símbolo es inmutable (`const` o `#define`).

### 2.2. Gramática y Estructuras de Control
*   **Preprocesador:** La regla `preprocesador` permite combinar libremente `#include`, `#define` (con o sin punto y coma) y `const` al inicio del archivo.
*   **Sentencias Selectivas e Iterativas:** Se añadieron reglas para `if`, `if-else` y `while`. Se utilizan las directivas `%prec IFX` y `%nonassoc ELSE` para resolver la ambigüedad del *dangling-else* (el else siempre se asocia al if más cercano).
*   **Recuperación de Errores:** En las producciones principales (`programa`, `funcion`, `sentencias`), se utiliza el token especial `error` junto con `yyerrok;`. Esto le indica a Bison que, si encuentra un error sintáctico, se recupere y continúe analizando el resto del archivo en lugar de abortar, permitiendo reportar múltiples errores en una sola ejecución.

### 2.3. Acciones Semánticas (Validaciones)
*   **Manejo de Ámbitos:** La función `resolver()` busca un identificador primero en el ámbito local de la función actual y luego en el ámbito global. Si no lo encuentra, reporta "variable no declarada".
*   **Protección de Constantes:** En la regla de asignación `ID = expresion`, se busca el identificador. Si tiene la bandera de constante o macro activa, se lanza un error semántico indicando que no se puede modificar.
*   **Validación de Aridad y Tipos:** La función `llamar()` compara la firma de la función (ej. `"ii"`) con los tipos de los argumentos pasados. Si la cantidad no coincide, reporta error de aridad. Si un argumento es `double` pero se esperaba `int`, reporta incompatibilidad de tipos.
*   **Validación de Condiciones:** La función `verificar_condicion()` se ejecuta en las reglas de `if` y `while`, asegurando que la expresión evaluada sea de tipo numérico (`int` o `double`).
*   **Validación de Retorno:** La función `retorno()` verifica que una función declarada como `int` no retorne un valor `double`.

---

## 3. Interfaz de Usuario (`ncurses`)

Para cumplir con el requerimiento de imprimir la tabla de símbolos y el resumen de errores de forma clara, se integró la librería **ncurses**.

*   **Captura de Errores:** En lugar de imprimir los errores inmediatamente con `printf`, la función `error_sem()` guarda cada mensaje en un arreglo `lista_errores`.
*   **Diseño de Paneles:** La función `dibujar_interfaz()` se ejecuta al finalizar el análisis. Utiliza `newwin()` para dividir la pantalla en dos ventanas:
    *   **Panel Superior:** Muestra la tabla de símbolos con columnas alineadas (Nombre, Clase, Tipo, Ámbito, Aridad, Const).
    *   **Panel Inferior:** Muestra la lista de errores detectados y el resumen final (Léxicos, Sintácticos, Semánticos).
*   **Colores y Adaptabilidad:** Se utilizan colores (verde para éxito, rojo para errores) y el diseño se adapta dinámicamente al tamaño de la terminal para evitar desbordamientos. El programa espera a que el usuario presione una tecla antes de cerrar la interfaz.

---

## 4. Función `main` y Flujo de Ejecución
El flujo del programa es el siguiente:
1.  Se recibe el nombre del archivo `.c` por línea de comandos.
2.  Se abre el archivo y se asigna a `yyin`.
3.  Se llama a `yyparse()`, que inicia el análisis léxico y sintáctico.
4.  Al finalizar (con o sin errores), `yyparse()` llama a `dibujar_interfaz()` para mostrar los resultados.
5.  El programa retorna un código de error (distinto de 0) si hubo errores semánticos o sintácticos.

---

## 5. Automatización con `Makefile`

Se implementó un archivo `Makefile` para automatizar la compilación y la **depuración** del proyecto. Dado que Flex y Bison generan archivos intermedios (`.c` y `.h`), es común que al hacer cambios en las reglas o en la gramática, los archivos antiguos queden "colgados" y causen errores de compilación. 

El `Makefile` soluciona esto mediante dos comandos principales:

*   **`make clean`:** Elimina los archivos generados previamente (`lex.yy.c`, `parser.tab.c`, `parser.tab.h`) y el ejecutable `slimc`. Esto garantiza que la siguiente compilación se haga desde cero (entorno limpio).
*   **`make`:** Ejecuta en orden los comandos de `flex`, `bison` y `gcc`, enlazando automáticamente la librería `ncurses` (`-lncurses`). 
