#!/bin/bash
set -e
apt-get update && apt-get install -y live-build
mkdir /tmp/b && cd /tmp/b
lb config --distribution trixie --archive-areas "main contrib non-free-firmware" --debian-installer none \
  --bootappend-live "boot=live components quiet locales=pt_BR.UTF-8 keyboard-layouts=br timezone=America/Sao_Paulo"

cat > config/package-lists/pixel.list.chroot <<EOF
xorg lightdm openbox picom tint2 jgmenu pcmanfm gvfs-backends lxterminal mousepad ristretto mpv synaptic flatpak sudo
network-manager-gnome pipewire-audio pavucontrol volumeicon-alsa gnome-themes-extra python3-tk python3-pil
firefox-esr firefox-esr-l10n-pt-br firefox-esr-l10n-es-es firefox-esr-l10n-fr firefox-esr-l10n-de firefox-esr-l10n-it firefox-esr-l10n-ja fonts-noto-cjk
firmware-misc-nonfree firmware-iwlwifi firmware-realtek firmware-sof-signed
supertux gnome-mines gnome-sudoku gnome-2048 quadrapassel aisleriot gnome-chess iagno gnome-mahjongg four-in-a-row
supertuxkart neverball neverputt extremetuxracer python3-pygame xinput x11-utils
EOF

R=config/includes.chroot
S=$R/etc/skel
mkdir -p $R/usr/share/fonts/pixel $R/usr/local/bin $R/usr/share/themes/Pixel/openbox-3 $R/etc/fonts \
  $S/Desktop $S/Documents $S/.config/{openbox,tint2,jgmenu,gtk-3.0,pixel,libfm}
cp /src/dogicapixel.ttf $R/usr/share/fonts/pixel/

cat > $R/etc/fonts/local.conf <<EOF
<fontconfig><match target="font"><edit name="antialias" mode="assign"><bool>false</bool></edit></match></fontconfig>
EOF
cat > $S/.config/gtk-3.0/settings.ini <<EOF
[Settings]
gtk-theme-name=HighContrast
gtk-icon-theme-name=HighContrast
gtk-font-name=Dogica Pixel 12
EOF
cat > $S/.config/libfm/libfm.conf <<EOF
[config]
quick_exec=1
EOF

# janelas: barra de título preta, borda branca
cat > $R/usr/share/themes/Pixel/openbox-3/themerc <<EOF
border.width: 3
border.color: #ffffff
padding.width: 6
padding.height: 4
window.*.title.bg: flat solid
window.*.title.bg.color: #000000
window.*.label.bg: parentrelative
window.*.label.text.color: #ffffff
window.*.button.*.bg: flat solid
window.*.button.*.bg.color: #ffffff
window.*.button.*.image.color: #000000
menu.items.bg: flat solid
menu.items.bg.color: #000000
menu.items.text.color: #ffffff
menu.items.active.bg: flat solid
menu.items.active.bg.color: #ffffff
menu.items.active.text.color: #000000
EOF
mkdir -p config/hooks/normal
cat > config/hooks/normal/10-pixel.hook.chroot <<'EOF'
#!/bin/sh
sed -i 's|<name>Clearlooks</name>|<name>Pixel</name>|' /etc/xdg/openbox/rc.xml
fc-cache -f
EOF
chmod +x config/hooks/normal/10-pixel.hook.chroot

cat > $S/.config/openbox/autostart <<'EOF'
pixel-config --init
pcmanfm --desktop &
pixel-som &
tint2 &
nm-applet &
volumeicon &
EOF

cat > $S/.config/tint2/tint2rc <<EOF
rounded = 0
border_width = 2
background_color = #000000 100
border_color = #ffffff 100
panel_items = PTSC
panel_size = 100% 40
panel_position = bottom center horizontal
panel_background_id = 1
button = new
button_text = Iniciar
button_font = Dogica Pixel 12
button_font_color = #ffffff 100
button_background_id = 1
button_padding = 12 4
button_lclick_command = jgmenu --csv-file=\$HOME/.config/pixel/menu.csv
taskbar_padding = 4 2 4
task_maximum_size = 320 34
task_font = Dogica Pixel 12
task_font_color = #ffffff 100
task_background_id = 1
systray_padding = 6 2 6
time1_format = %H:%M
time1_font = Dogica Pixel 12
clock_font_color = #ffffff 100
EOF

cat > $S/.config/jgmenu/jgmenurc <<EOF
position_mode = fixed
menu_valign = bottom
menu_margin_y = 40
menu_width = 360
item_height = 34
font = Dogica Pixel 12
menu_border = 2
color_menu_bg = #000000 100
color_menu_border = #ffffff 100
color_norm_fg = #ffffff 100
color_sel_fg = #000000 100
color_sel_bg = #ffffff 100
EOF

cat > $S/.config/pixel/menu.csv <<EOF
Internet,firefox-esr
Arquivos,pcmanfm
Jogos,^checkout(jogos)
Programas,^checkout(prog)
Configurações,pixel-config
Desligar filtro (teste),pkill -x picom
Reiniciar,systemctl reboot
Desligar,systemctl poweroff
^tag(jogos)
SuperTux,supertux2
Campo minado,gnome-mines
Sudoku,gnome-sudoku
2048,gnome-2048
Corrida de kart 3D,supertuxkart
Bola no labirinto 3D,neverball
Minigolfe 3D,neverputt
Pinguim na neve 3D,etr
Blocos,quadrapassel
Paciência,sol
Xadrez,gnome-chess
Reversi,iagno
Mahjongg,gnome-mahjongg
Quatro em linha,four-in-a-row
^tag(prog)
Terminal,lxterminal
Texto,mousepad
Imagens,ristretto
Vídeos,mpv --player-operation-mode=pseudo-gui
Instalar programas,sudo synaptic
EOF

cat > $R/usr/local/bin/pixel-config <<'EOF'
#!/usr/bin/env python3
import os, sys, time, shutil, random, subprocess, tkinter as tk
from tkinter import filedialog
from PIL import Image, ImageDraw

CASA = os.path.expanduser("~")
DIR = CASA + "/.config/pixel"
PAPEIS = DIR + "/wallpapers"
CORES = {"Preto e branco": ("000000", "ffffff"), "Game Boy": ("0f380f", "9bbc0f"), "Âmbar": ("1a0f00", "ffb000"),
         "Oceano": ("0b1e3f", "8fe3ff"), "Algodão doce": ("3b1f4a", "ffc2e2"), "Terminal": ("001200", "33ff66")}

def filtro(nome=None, ligado=True):
    if nome:
        a, b = (", ".join(str(int(c[i:i+2], 16) / 255) for i in (0, 2, 4)) for c in CORES[nome])
        glsl = """#version 330
in vec2 texcoord;
uniform sampler2D tex;
vec4 default_post_processing(vec4 c);
vec4 window_shader() {
    vec4 c = texelFetch(tex, ivec2(texcoord), 0);
    float m[16] = float[](0.,8.,2.,10.,12.,4.,14.,6.,3.,11.,1.,9.,15.,7.,13.,5.);
    ivec2 p = (ivec2(gl_FragCoord.xy) / 2) %% 4;
    float l = dot(c.rgb / max(c.a, .001), vec3(.299, .587, .114));
    float v = step(CORTE, l);
    return default_post_processing(vec4(mix(vec3(%s), vec3(%s), v) * c.a, c.a));
}
""" % (a, b)
        open(DIR + "/tema.glsl", "w").write(glsl.replace("CORTE", ".62"))
        open(DIR + "/pontos.glsl", "w").write(glsl.replace("CORTE", "mix(.5, (m[p.y * 4 + p.x] + .5) / 16., .7)"))
    subprocess.run(["pkill", "-x", "picom"])
    if ligado:
        regra = " || ".join(["window_type = 'desktop'"] + [f"class_g *= '{c}'" for c in ("upertux", "everball", "everputt", "etr", "istretto", "mpv")])
        time.sleep(.5)
        subprocess.Popen(["picom", "--backend", "glx", "--no-use-damage", "--window-shader-fg", DIR + "/tema.glsl",
                          "--window-shader-fg-rule", f"{DIR}/pontos.glsl:{regra}"])

def papel(caminho):
    subprocess.run(["pcmanfm", "--set-wallpaper", caminho, "--wallpaper-mode=crop"])
    open(DIR + "/atual", "w").write(caminho)

def gerar():
    os.makedirs(PAPEIS, exist_ok=True)
    for nome in ("Montanha", "Cidade", "Espaço", "Mar", "Floresta", "Grade"):
        random.seed(3)
        im = Image.new("L", (480, 270), 0); d = ImageDraw.Draw(im)
        if nome != "Grade":
            for _ in range(60): d.point((random.randrange(480), random.randrange(190)), 255)
            d.ellipse((400, 25, 448, 73), 255)
            for x, y in ((412, 37), (430, 52), (418, 58)): d.ellipse((x, y, x+6, y+6), 0)
        if nome == "Montanha":
            d.line([(250, 222), (330, 205), (365, 190), (390, 200), (420, 172), (445, 190), (480, 182)], 255, 3)
            d.polygon([(400, 186), (420, 172), (434, 183), (420, 182), (410, 190)], 255)
        if nome == "Cidade":
            for x in range(0, 480, 40):
                topo = random.randrange(130, 210); d.rectangle((x, topo, x+36, 270), 0, 255)
                for y in range(topo+8, 230, 14):
                    for i in (6, 16, 26):
                        if random.random() < .4: d.rectangle((x+i, y, x+i+4, y+6), 255)
        if nome == "Espaço":
            d.ellipse((190, 80, 290, 180), 110, 255); d.arc((150, 105, 330, 160), 0, 360, 255, 3)
        if nome in ("Mar", "Montanha"):
            for i, y in enumerate(range(226, 250, 5)): d.line((270+i*14, y, 470-i*18, y), 255, 2)
        if nome == "Floresta":
            for x in range(10, 480, 34):
                t = random.randrange(150, 200)
                for y in range(t, 240, 16): d.polygon([(x, y), (x-18, y+24), (x+18, y+24)], 90, 255)
        if nome == "Grade":
            for x in range(0, 480, 16): d.line((x, 0, x, 270), 90)
            for y in range(0, 270, 16): d.line((0, y, 480, y), 90)
        im.resize((1920, 1080), Image.NEAREST).save(f"{PAPEIS}/{nome}.png")

def icones():
    atalhos = {"Meu PC": "pcmanfm /", "Documentos": f"pcmanfm {CASA}/Documents",
               "Lixeira": "pcmanfm trash:///", "Internet": "firefox-esr"}
    for n, cmd in atalhos.items():
        im = Image.new("RGBA", (32, 32)); d = ImageDraw.Draw(im); w = "white"
        if n == "Meu PC": d.rectangle((6, 2, 26, 20), None, w, 3); d.rectangle((3, 24, 29, 28), None, w, 2)
        elif n == "Documentos": d.rectangle((3, 6, 13, 10), w); d.rectangle((3, 10, 28, 27), w)
        elif n == "Lixeira":
            d.rectangle((7, 3, 25, 6), w); d.polygon([(8, 9), (24, 9), (22, 29), (10, 29)], w)
            for x in (13, 19): d.line((x, 13, x, 25), "black", 2)
        else:
            d.ellipse((3, 3, 29, 29), None, w, 2); d.ellipse((10, 3, 22, 29), None, w, 2); d.line((3, 16, 29, 16), w, 2)
        im.resize((64, 64), Image.NEAREST).save(f"{DIR}/{n}.png")
        arq = f"{CASA}/Desktop/{n}.desktop"
        open(arq, "w").write(f"[Desktop Entry]\nType=Application\nName={n}\nExec={cmd}\nIcon={DIR}/{n}.png\n")

if "--init" in sys.argv:
    if not os.path.exists(PAPEIS): gerar(); icones()
    filtro(None if os.path.exists(DIR + "/tema.glsl") else "Preto e branco")
    atual = DIR + "/atual"
    c = open(atual).read() if os.path.exists(atual) else PAPEIS + "/Montanha.png"
    subprocess.Popen(["sh", "-c", 'sleep 3; pcmanfm --set-wallpaper "$1" --wallpaper-mode=crop', "sh", c])
    sys.exit()

j = tk.Tk(); j.title("Configurações"); j.option_add("*Font", "{Dogica Pixel} 12")
def titulo(t): tk.Label(j, text=t).pack(pady=(12, 4))
def botao(f, t, acao): tk.Button(f, text=t, command=acao, bd=3).pack(side="left", padx=3, pady=3)
def linha(): f = tk.Frame(j); f.pack(padx=10); return f
titulo("Cor do sistema")
for i, n in enumerate(CORES):
    if i % 3 == 0: f = linha()
    botao(f, n, lambda n=n: filtro(n))
titulo("Wallpaper")
for i, a in enumerate(sorted(os.listdir(PAPEIS))):
    if i % 3 == 0: f = linha()
    botao(f, a[:-4], lambda a=a: papel(f"{PAPEIS}/{a}"))
def meu():
    a = filedialog.askopenfilename(filetypes=[("Imagens", "*.png *.jpg *.jpeg")])
    if a: papel(shutil.copy(a, PAPEIS))
botao(linha(), "Usar minha imagem", meu)
titulo("Filtro 1 bit")
f = linha(); botao(f, "Ligar", lambda: filtro()); botao(f, "Desligar", lambda: filtro(ligado=False))
titulo("Volume")
try: vols = [int(x) for x in open(DIR + "/volume").read().split()]
except Exception: vols = [40, 60]
def salvar(*_): open(DIR + "/volume", "w").write(f"{m.get()} {e.get()}")
m, e = (tk.Scale(j, from_=0, to=100, orient="horizontal", length=360, label=t) for t in ("Música", "Efeitos"))
for barra, v in zip((m, e), vols):
    barra.set(v); barra.config(command=salvar); barra.pack()
j.mainloop()
EOF
chmod +x $R/usr/local/bin/pixel-config

cat > $R/usr/local/bin/pixel-som <<'EOF'
#!/usr/bin/env python3
import os, math, time, array, random, threading, subprocess
import pygame
R = 22050
DIR = os.path.expanduser("~/.config/pixel")
pygame.mixer.init(R, -16, 1, 512, allowedchanges=0)
pygame.mixer.set_reserved(2)
def som(dur, notas):
    b = array.array("h", [0]) * int(R * dur)
    for ini, d, f, v in notas:
        for i in range(int(d * R)):
            k = (int(ini * R) + i) % len(b)
            env = min(1, i / (R * min(.3, d / 4))) * (1 - i / (d * R))
            b[k] = max(-32000, min(32000, b[k] + int(math.sin(6.283 * f * i / R) * env * v * 32000)))
    return pygame.mixer.Sound(buffer=b.tobytes())
random.seed(5)
escala = [262, 294, 330, 392, 440, 523, 587]
calma = som(32, [(i * 8, 8, f, .08) for i, a in enumerate((131, 110, 87, 98)) for f in (a, a * 1.5)] +
                [(i * 2, 3, random.choice(escala), .12) for i in range(16)])
jogo = som(8, [(i * .25, .22, escala[(0, 2, 4, 5, 3, 1)[i % 6]] * 2, .08) for i in range(32)] +
              [(i, .6, (131, 175, 196, 131)[i // 2], .2) for i in range(8)])
clique = som(.04, [(0, .04, 900, .5)])
abrir = som(.2, [(0, .1, 523, .3), (.08, .12, 784, .3)])
fechar = som(.2, [(0, .1, 784, .3), (.08, .12, 523, .3)])
faixas = [pygame.mixer.Channel(0), pygame.mixer.Channel(1)]
faixas[0].play(calma, -1); faixas[1].play(jogo, -1)
def cliques():
    p = subprocess.Popen(["stdbuf", "-oL", "xinput", "test-xi2", "--root"], stdout=subprocess.PIPE, text=True)
    apertou = False
    for l in p.stdout:
        if "EVENT" in l: apertou = "RawButtonPress" in l
        elif apertou and l.strip() in ("detail: 1", "detail: 2", "detail: 3"): clique.play()
threading.Thread(target=cliques, daemon=True).start()
def xprop(*a): return subprocess.run(["xprop", *a], capture_output=True, text=True).stdout
janelas = {}
while True:
    ids = [w.strip(",") for w in xprop("-root", "_NET_CLIENT_LIST").split() if w.startswith("0x")]
    novas = [w for w in ids if w not in janelas]
    velhas = [w for w in janelas if w not in ids]
    for w in novas: janelas[w] = xprop("-id", w, "WM_CLASS").lower()
    for w in velhas: del janelas[w]
    try: mus, efe = (int(x) / 100 for x in open(DIR + "/volume").read().split())
    except Exception: mus, efe = .4, .6
    for s in (clique, abrir, fechar): s.set_volume(efe)
    if novas: abrir.play()
    elif velhas: fechar.play()
    abertas = " ".join(janelas.values())
    com_som = any(n in abertas for n in ("supertux", "neverball", "neverputt", '"etr"'))
    mudo = any(n in abertas for n in ("gnome-", "quadrapassel", "aisleriot", "iagno", "four-in"))
    faixas[0].set_volume(0 if com_som or mudo else mus)
    faixas[1].set_volume(mus if mudo and not com_som else 0)
    time.sleep(.7)
EOF
chmod +x $R/usr/local/bin/pixel-som

lb build
cp *.iso /src/pixelos-1bit.iso
