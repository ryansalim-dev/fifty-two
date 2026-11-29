import json, statistics as st, sys
R = json.load(open(sys.argv[1] if len(sys.argv)>1 else 'results2.json'))
cfgs = []
for k in R:
    c = k.split(':')[0]
    if c not in cfgs: cfgs.append(c)
print(f"{'config':22} {'greedy':>6} {'instinct':>8} {'expert':>6} {'skill/sd':>8} {'inst>gr%':>8} {'exp>gr%':>7} {'diffTurn%':>9} {'live':>5} {'cv':>5} {'burns':>5} {'bty':>4}")
for c in cfgs:
    g = R[f'{c}:greedy']; i = R[f'{c}:instinct']
    e = R.get(f'{c}:expert') or R[f'{c}:planner']
    ms = lambda rs: st.mean(r['score'] for r in rs)
    sd = st.pstdev(r['score'] for r in e)
    win_i = sum(a['score']>b['score'] for a,b in zip(i,g))/len(g)
    win_e = sum(a['score']>b['score'] for a,b in zip(e,g))/len(g)
    turns = sum(len(r['live']) for r in e); diff = sum(r['diff'] for r in e)
    live = st.mean(x for r in e for x in r['live'])
    print(f"{c:22} {ms(g):6.1f} {ms(i):8.1f} {ms(e):6.1f} {(ms(e)-ms(g))/sd:8.2f} {100*win_i:8.0f} {100*win_e:7.0f} {100*diff/turns:9.0f} {live:5.1f} {sd/ms(e):5.2f} {st.mean(r['burns'] for r in e):5.1f} {st.mean(r['bounties_done'] for r in e):4.1f}")
