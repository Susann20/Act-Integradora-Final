# SlimC Compiler - Actividad Integradora Final

Este proyecto implementa el front-end de un compilador ligero (SlimC) para un subconjunto del lenguaje C, utilizando **Flex** (análisis léxico), **Bison** (análisis sintáctico y semántico) y **ncurses** para una interfaz gráfica en terminal (TUI).

## Estructura del Proyecto

*   `lexer.l`: Especificación del analizador léxico (tokens, directivas, operadores).
*   `parser.y`: Gramática, análisis semántico, tabla de símbolos e interfaz ncurses integrada.
*   `correcto.c`: Caso de prueba válido (debe compilar sin errores).
*   `errores.c`: Caso de prueba con errores léxicos, sintácticos y semánticos.

*(Nota: La tabla de símbolos se encuentra integrada en `parser.y`).*

## Requisitos previos

Antes de comenzar, se deben tener instaladas las siguientes herramientas y librerías en un entorno Ubuntu (WSL):

```bash
sudo apt update
sudo apt install flex bison gcc make libncurses-dev
```
## Cómo compilar y ejecutar (Paso a paso)

### 1. Preparar el entorno en Visual Studio Code
1. Abrir **Visual Studio Code**.
2. Ir al menú **Archivo > Abrir carpeta...** (File > Open Folder) y seleccionar la carpeta raíz del proyecto (`proyecto-final-slimc`).
3. Abrir la terminal integrada de VS Code (`Ctrl + ñ` o en el menú **Terminal > Nueva Terminal**).
4. **Importante:** La terminal debe estar usando la extensión de **WSL (Ubuntu)**. Se puede verificar porque el prompt de la terminal debe mostrar algo como `usuario@maquina:~/...`. 

### 2. Compilar el compilador
En la terminal integrada (con el perfil de WSL seleccionado), ejecuta los siguientes comandos en orden:

```bash
# 1. Generar el analizador léxico a partir de lexer.l
flex lexer.l

# 2. Generar el parser y su cabecera a partir de parser.y
bison -d parser.y

# 3. Compilar todo y enlazar la librería ncurses para la interfaz
gcc -o slimc lex.yy.c parser.tab.c -lncurses

### 3. Ejecutar los casos de prueba
Una vez generado el ejecutable `slimc`, puedes probarlo con los dos archivos incluidos.
```

> **Nota:** La interfaz utiliza la librería `ncurses`. La ventana de la terminal debe tener un tamaño mínimo de **120 x 40 px** para que los paneles se visualicen correctamente. 

*   **Probar el código válido:**
    ```bash
    ./slimc correcto.c
    ```
**Resultado esperado**: Un panel en color verde indicando "COMPILACION EXITOSA" y la tabla de símbolos generada.

*   **Probar el código incorrecto:**
    ```bash
    ./slimc errores.c
    ```
**Resultado esperado**: Un panel en color rojo listando los 7 errores semánticos detectados, indicando la línea exacta y el tipo de error (constantes modificadas, aridad, variables no declaradas, etc.).

### Para salir de la interfaz, presiona cualquier tecla