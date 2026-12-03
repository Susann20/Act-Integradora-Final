# Nombre del ejecutable final
TARGET = slimc

# Archivos fuente
LEXER = lexer.l
PARSER = parser.y

# Archivos generados
LEX_C = lex.yy.c
PARSER_C = parser.tab.c
PARSER_H = parser.tab.h

all: $(TARGET)

$(TARGET): $(LEX_C) $(PARSER_C)
	gcc -o $(TARGET) $(LEX_C) $(PARSER_C) -lncurses

$(LEX_C): $(LEXER)
	flex $(LEXER)

$(PARSER_C) $(PARSER_H): $(PARSER)
	bison -d $(PARSER)

clean:
	rm -f $(LEX_C) $(PARSER_C) $(PARSER_H) $(TARGET)

.PHONY: all clean