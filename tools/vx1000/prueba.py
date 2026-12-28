"""Pasa la imagen y el sonido de referencia a un vídeo: python3 prueba.py entrada.mp4 salida.mp4 [noche 0..1]
Hace falta ffmpeg y: pip install numpy scipy numba opencv-python-headless"""
import sys, subprocess, wave, tempfile, os
import cv2, numpy as np
from vx import vx, escena
from compacto import compacto, igual
def sonido2(x): return igual(x, compacto(x, 2.1, 1.5, 1.0))   # el que eligió el usuario
if __name__ == '__main__':
    e, s = sys.argv[1:3]; noche = float(sys.argv[3]) if len(sys.argv) > 3 else None
    r = subprocess.run(['ffmpeg','-v','error','-i',e,'-vn','-ac','2','-ar','48000','-f','f32le','-'], capture_output=True).stdout
    c = cv2.VideoCapture(e); fps = c.get(5); L = []
    while True:
        k, f = c.read()
        if not k: break
        L.append(f)
    E = escena(L[len(L)//2]); g = np.random.default_rng(3); h, w = L[0].shape[:2]; t = tempfile.mktemp('.wav'); a = []
    if len(r) > 48000*4:
        y = sonido2(np.frombuffer(r, np.float32).reshape(-1, 2).astype(float)); q = wave.open(t, 'wb'); q.setnchannels(2); q.setsampwidth(2); q.setframerate(48000); q.writeframes((y.clip(-1,1)*32767).astype(np.int16).tobytes()); q.close(); a = ['-i', t, '-c:a', 'aac', '-b:a', '256k']
    p = subprocess.Popen(['ffmpeg','-v','error','-y','-f','rawvideo','-pix_fmt','bgr24','-s',f'{w}x{h}','-r',str(fps),'-i','-',*a,'-c:v','libx264','-crf','18','-pix_fmt','yuv420p',s], stdin=subprocess.PIPE)
    for f in L: p.stdin.write(vx(f, E, noche=noche, rng=g).tobytes())
    p.stdin.close(); p.wait(); os.path.exists(t) and os.remove(t); print(E, len(L), 'fotogramas')
