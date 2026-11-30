%option noyywrap noinput nounput yylineno
%{
#include <string.h>
#include "parser.tab.h"
#define YY_USER_ACTION yylloc.first_line = yylineno;
%}

ID      [a-zA-Z_][a-zA-Z_0-9]*
D       [0-9]
EXP     [eE][+-]?{D}+
REAL    ({D}+"."{D}*|"."{D}+)({EXP})?|{D}+{EXP}

%%
"#include"[ \t]*"<"[^>"]*">"   return CABECERA;
"#define"                      return DEFINE;
"const"                       return CONST;
"int"                         return INT;
"double"                      return DOUBLE;
"return"                      return RETURN;
"main"                        return MAIN;
"printf"                       return PRINTF;
"if"                          return IF;
"else"                        return ELSE;
"while"                       return WHILE;

"=="                          return EQ;
"!="                          return NE;
"<="                          return LE;
">="                          return GE;
"&&"                          return AND;
"||"                          return OR;
"!"                           return NOT;
"<"                           return LT;
">"                           return GT;

{REAL}                        return DECIMAL;
{D}+                          return ENTERO;
{ID}                          {
                                  if (yyleng >= sizeof yylval.nombre) return INVALIDO;
                                  strcpy(yylval.nombre, yytext);
                                  return ID;
                              }
\"([^\"\\\n]|\\.)*\"            return TEXTO;

"/*"([^*]|\*+[^*/])*\*+"/"      ;   /* comentario multilinea; yylineno se actualiza solo */
"//"[^\n]*                      ;   /* comentario de una linea */

[ \t\r\n]+                      ;
.                               return (unsigned char)yytext[0];
%%