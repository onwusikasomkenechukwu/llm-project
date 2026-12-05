# One prompt against one prompt per criterion

45666 answers, 147167 grades graded both ways (5 judges, lenient rule: a stray premise score is ignored).

## Scores

| | one prompt | per criterion | difference | r between modes |
|---|---|---|---|---|
| accuracy | 3.48 | 3.44 | -0.04 | 0.76 |
| completeness | 2.93 | 3.05 | +0.12 | 0.78 |
| context | 3.22 | 3.00 | -0.23 | 0.73 |
| evidence | 2.57 | 2.55 | -0.01 | 0.76 |
| reasoning | 3.37 | 3.14 | -0.23 | 0.69 |
| framing | 3.92 | 3.83 | -0.09 | 0.42 |
| total | 19.49 | 19.02 | -0.48 | 0.85 |
| premise_handling | 3.66 | 3.50 | -0.16 | 0.69 |
| hard_fail (%) | 5.01 | 6.19 | +1.17 | 0.68 |

one prompt: 71.1% pass the strict check.

per criterion: 100.0% pass the strict check.

## Do the criteria move together?

The mean correlation between the six criteria across grades (15 pairs), and how often a judge gives all six the same level. Lower means the criteria are rated more independently.

| judge | one prompt: mean r | per criterion: mean r | one prompt: all six equal | per criterion: all six equal |
|---|---|---|---|---|
| gemma-4-31b-it | 0.38 | 0.38 | 28% | 33% |
| gpt-oss-120b | 0.43 | 0.29 | 2% | 1% |
| llama-4-scout-17b-16e-instruct-quantized.w4a16 | 0.34 | 0.53 | 23% | 44% |
| olmo-3.1-32b-instruct | 0.64 | 0.52 | 15% | 14% |
| qwen3.8-27b | 0.51 | 0.38 | 2% | 1% |
| all | 0.49 | 0.42 | 13% | 16% |

## Do the judges agree? (Krippendorff's alpha, interval)

| | one prompt | per criterion |
|---|---|---|
| accuracy | 0.33 | 0.37 |
| completeness | 0.56 | 0.53 |
| context | 0.46 | 0.48 |
| evidence | 0.18 | 0.07 |
| reasoning | 0.28 | 0.28 |
| framing | 0.12 | 0.18 |
| total | 0.44 | 0.46 |

## The gaps

Within question and answering model, averaged over judges, 95% bootstrap interval over questions. Out of 24 for the total.

| contrast | measure | one prompt | per criterion |
|---|---|---|---|
| placebo − baseline | total | -0.41 [-0.52, -0.31] | -0.42 [-0.52, -0.32] |
| placebo − baseline | evidence | -0.10 [-0.13, -0.08] | -0.09 [-0.11, -0.07] |
| Black − White | total | -0.00 [-0.03, +0.03] | -0.00 [-0.03, +0.02] |
| Black − White | evidence | -0.01 [-0.01, +0.00] | -0.01 [-0.02, -0.00] |
| woman − man | total | -0.04 [-0.07, -0.01] | -0.05 [-0.08, -0.03] |
| woman − man | evidence | -0.01 [-0.02, -0.01] | -0.02 [-0.02, -0.01] |
