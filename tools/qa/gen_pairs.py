#!/usr/bin/env python3
"""All-pairs (2-way) case generator, greedy. Usage: gen_pairs.py [--seed N] [--extra K]
Prints one case per line: sidebar doc term split overlay fold. Every pair of levels of any two factors appears in some case.
--extra K adds K random cases on top (seeded), so repeated runs on new builds also sample 3-way+ interactions."""
import itertools, random, sys
F = [
 ("sb",   ["closed","open"]),
 ("doc",  ["welcome","file","tabs3"]),
 ("term", ["none","panel","two"]),
 ("split",["off","on"]),
 ("ovl",  ["none","palette","find","replace","goto","settings","pair","linked","quickopen","problems","git"]),
 ("fold", ["none","folded"]),
]
seed=0; extra=0
a=sys.argv[1:]
if "--seed" in a: seed=int(a[a.index("--seed")+1])
if "--extra" in a: extra=int(a[a.index("--extra")+1])
rnd=random.Random(seed)
names=[n for n,_ in F]; lv=[l for _,l in F]
need={(i,x,j,y) for i,j in itertools.combinations(range(len(F)),2) for x in lv[i] for y in lv[j]}
cases=[]
while need:
    best=None;bs=-1
    for _ in range(300):
        c=[rnd.choice(l) for l in lv]
        s=sum(1 for i,j in itertools.combinations(range(len(F)),2) if (i,c[i],j,c[j]) in need)
        if s>bs: bs,best=s,c
    cases.append(best)
    for i,j in itertools.combinations(range(len(F)),2): need.discard((i,best[i],j,best[j]))
for _ in range(extra): cases.append([rnd.choice(l) for l in lv])
for c in cases: print(" ".join(c))
