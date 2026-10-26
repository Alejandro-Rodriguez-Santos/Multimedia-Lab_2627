# Material para la presentación de Multimedia

- `informe.tex`: informe técnico de estudio (A4).
- `diapositivas.html`: presentación principal en HTML, autónoma y sin dependencias externas; 13 láminas en blanco cálido con acentos amarillos. Ábrela directamente en un navegador. Usa ←/→, espacio o los botones inferiores para navegar; pulsa F para pantalla completa. Para guardarla en PDF: imprimir desde el navegador con fondos activados.
- `diapositivas.tex`: versión alternativa anterior en Beamer.

Solo el informe y la versión alternativa Beamer necesitan una distribución TeX que incluya Beamer, TikZ, Babel español, `lmodern`, `microtype` y los paquetes LaTeX habituales:

```bash
cd docs/presentacion
pdflatex -interaction=nonstopmode -halt-on-error informe.tex
pdflatex -interaction=nonstopmode -halt-on-error informe.tex
pdflatex -interaction=nonstopmode -halt-on-error diapositivas.tex
pdflatex -interaction=nonstopmode -halt-on-error diapositivas.tex
```

La segunda pasada resuelve índice, referencias y número total de diapositivas. Los fuentes no necesitan imágenes ni recursos remotos. Edita la portada si quieres añadir nombres, grupo o profesor. En este entorno no está instalado un compilador TeX, por lo que los PDF de LaTeX no se han generado aquí.
