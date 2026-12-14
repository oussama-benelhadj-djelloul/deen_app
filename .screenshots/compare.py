# Compares two screenshot folders, ignoring the system status bar (top 60 px)
# and the "time until next prayer" countdown (changes every minute).
import sys, os, glob
import numpy as np
from PIL import Image
a_dir, b_dir = sys.argv[1:3]
COUNTDOWN = (60, 1200, 450, 1290)  # x0, y0, x1, y1 on 1080x2400
allok = True
for f in sorted(glob.glob(os.path.join(a_dir, '*.png'))):
    n = os.path.basename(f)
    a = np.asarray(Image.open(f).convert('RGB')).astype(int)
    b = np.asarray(Image.open(os.path.join(b_dir, n)).convert('RGB')).astype(int)
    d = np.abs(a - b).max(axis=2)
    d[:60] = 0
    if n.startswith(('03_', '04_')):
        x0, y0, x1, y1 = COUNTDOWN; d[y0:y1, x0:x1] = 0
    cnt = int((d > 0).sum()); mx = int(d.max())
    print(f'{n}: {"IDENTICAL" if cnt == 0 else f"{cnt} px differ, max delta {mx}/255"}')
    allok &= cnt == 0
print('ALL MATCH' if allok else 'DIFFERENCES')
