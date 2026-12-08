# Report skeleton

Copy this folder to `models/<name>/` (or wherever the line of work lives) and rename things to fit.

```
README.md          this file; replace with what the line of work is and how to run it
reproduce.py       regenerates every number and figure in the report
results_exp1.json  small results file written by reproduce.py (committed)
.gitignore         LaTeX intermediates and caches
report/
  report.tex       abstract, model, data and evaluation, experiment template
  references.bib
  generated/       tables and macros written by reproduce.py (committed)
  figures/         figures written by reproduce.py (committed)
  report.pdf       compiled PDF (committed); here the compiled skeleton, as an example
```

Build:

```bash
python reproduce.py                 # all experiments; or: python reproduce.py exp1
cd report && latexmk -pdf report.tex
```

`reproduce.py` runs with the standard library alone; it writes a figure only if `matplotlib` is installed, and the
report compiles either way. The example numbers are placeholders: replace `experiment_1()` with the real one.
See [../README.md](../README.md) for the rules the report follows.
