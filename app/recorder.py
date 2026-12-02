#!/usr/bin/env python3
"""
Mini-OBS — простой рекордер экрана/камеры для macOS.

Запись начинается и заканчивается ТОЛЬКО по явному нажатию пользователя
на кнопки в окне приложения. Никакого фонового/автоматического запуска
камеры или экрана при старте программы нет.

Требует: Python 3 (стандартный на macOS) и ffmpeg (brew install ffmpeg).
"""

import datetime
import os
import re
import subprocess
import tkinter as tk
from tkinter import messagebox, ttk


class MiniOBS(tk.Tk):
    def __init__(self):
        super().__init__()
        self.title("Mini-OBS")
        self.geometry("460x380")
        self.resizable(False, False)

        self.proc = None
        self.current_output = None
        self.output_dir = os.path.expanduser("~/Desktop/Recordings")
        os.makedirs(self.output_dir, exist_ok=True)

        self.mode = tk.StringVar(value="screen")
        self.screen_idx = tk.StringVar()
        self.cam_idx = tk.StringVar()
        self.audio_idx = tk.StringVar()

        self._build_ui()
        self._refresh_devices()

    # ---------- UI ----------

    def _build_ui(self):
        frm = ttk.Frame(self, padding=16)
        frm.pack(fill="both", expand=True)

        ttk.Label(frm, text="Что записывать:", font=("", 12, "bold")).pack(anchor="w")
        modes = [
            ("screen", "Экран"),
            ("camera", "Камера"),
            ("both", "Экран + камера (картинка в картинке)"),
        ]
        for val, label in modes:
            ttk.Radiobutton(frm, text=label, variable=self.mode, value=val).pack(anchor="w")

        ttk.Label(frm, text="Источник экрана:").pack(anchor="w", pady=(12, 0))
        self.screen_box = ttk.Combobox(frm, textvariable=self.screen_idx, state="readonly")
        self.screen_box.pack(fill="x")

        ttk.Label(frm, text="Источник камеры:").pack(anchor="w", pady=(8, 0))
        self.cam_box = ttk.Combobox(frm, textvariable=self.cam_idx, state="readonly")
        self.cam_box.pack(fill="x")

        ttk.Label(frm, text="Микрофон:").pack(anchor="w", pady=(8, 0))
        self.audio_box = ttk.Combobox(frm, textvariable=self.audio_idx, state="readonly")
        self.audio_box.pack(fill="x")

        ttk.Button(frm, text="Обновить список устройств", command=self._refresh_devices).pack(
            anchor="w", pady=(6, 0)
        )

        btns = ttk.Frame(frm)
        btns.pack(pady=18)
        self.start_btn = ttk.Button(btns, text="●  Начать запись", command=self.start)
        self.start_btn.pack(side="left", padx=6)
        self.stop_btn = ttk.Button(btns, text="■  Остановить", command=self.stop, state="disabled")
        self.stop_btn.pack(side="left", padx=6)

        self.status = ttk.Label(frm, text="Готово. Запись не идёт.", wraplength=420, justify="left")
        self.status.pack(pady=(4, 10))

        ttk.Button(
            frm, text="Открыть папку с записями", command=lambda: subprocess.run(["open", self.output_dir])
        ).pack()

    # ---------- Device discovery ----------

    def _refresh_devices(self):
        try:
            out = subprocess.run(
                ["ffmpeg", "-f", "avfoundation", "-list_devices", "true", "-i", ""],
                capture_output=True,
                text=True,
                timeout=10,
            ).stderr
        except FileNotFoundError:
            messagebox.showerror(
                "ffmpeg не найден",
                "Установите ffmpeg перед использованием:\n\n    brew install ffmpeg",
            )
            return

        video, audio = [], []
        section = None
        for line in out.splitlines():
            if "AVFoundation video devices" in line:
                section = "video"
                continue
            if "AVFoundation audio devices" in line:
                section = "audio"
                continue
            m = re.search(r"\[(\d+)]\s+(.*)", line)
            if m and section:
                entry = f"{m.group(1)}: {m.group(2)}"
                (video if section == "video" else audio).append(entry)

        self.screen_box["values"] = video
        self.cam_box["values"] = video
        self.audio_box["values"] = ["(без звука)"] + audio

        if video:
            screen_candidates = [v for v in video if "capture screen" in v.lower()]
            self.screen_idx.set(screen_candidates[0] if screen_candidates else video[0])
            cam_candidates = [v for v in video if "camera" in v.lower() or "facetime" in v.lower()]
            self.cam_idx.set(cam_candidates[0] if cam_candidates else video[-1])
        if audio:
            self.audio_idx.set(audio[0])
        else:
            self.audio_idx.set("(без звука)")

    @staticmethod
    def _idx(value):
        return value.split(":")[0].strip() if value else None

    # ---------- Recording control ----------

    def start(self):
        if self.proc is not None:
            return

        ts = datetime.datetime.now().strftime("%Y-%m-%d_%H-%M-%S")
        out_path = os.path.join(self.output_dir, f"recording_{ts}.mp4")
        mode = self.mode.get()

        audio_val = self.audio_idx.get()
        audio_idx = None if audio_val in (None, "", "(без звука)") else self._idx(audio_val)

        cmd = ["ffmpeg", "-y"]

        if mode == "screen":
            v = self._idx(self.screen_idx.get())
            a = audio_idx if audio_idx else "none"
            cmd += ["-f", "avfoundation", "-framerate", "30", "-i", f"{v}:{a}"]
            cmd += ["-vcodec", "libx264", "-preset", "veryfast", "-pix_fmt", "yuv420p", out_path]

        elif mode == "camera":
            v = self._idx(self.cam_idx.get())
            a = audio_idx if audio_idx else "none"
            cmd += ["-f", "avfoundation", "-framerate", "30", "-i", f"{v}:{a}"]
            cmd += ["-vcodec", "libx264", "-preset", "veryfast", "-pix_fmt", "yuv420p", out_path]

        else:  # both — picture-in-picture
            vs = self._idx(self.screen_idx.get())
            vc = self._idx(self.cam_idx.get())
            a = audio_idx if audio_idx else "none"
            cmd += ["-f", "avfoundation", "-framerate", "30", "-i", f"{vs}:none"]
            cmd += ["-f", "avfoundation", "-framerate", "30", "-i", f"{vc}:{a}"]
            filt = "[1:v]scale=320:-1[cam];[0:v][cam]overlay=W-w-20:H-h-20[outv]"
            cmd += ["-filter_complex", filt, "-map", "[outv]"]
            if audio_idx:
                cmd += ["-map", "1:a"]
            cmd += ["-vcodec", "libx264", "-preset", "veryfast", "-pix_fmt", "yuv420p", out_path]

        try:
            self.proc = subprocess.Popen(cmd, stdin=subprocess.PIPE)
        except FileNotFoundError:
            messagebox.showerror("ffmpeg не найден", "Установите ffmpeg: brew install ffmpeg")
            return

        self.current_output = out_path
        self.start_btn.config(state="disabled")
        self.stop_btn.config(state="normal")
        self.status.config(text=f"● Запись идёт...\n{out_path}")

    def stop(self):
        if self.proc is None:
            return
        try:
            self.proc.communicate(input=b"q", timeout=5)
        except Exception:
            self.proc.terminate()
        self.proc = None
        self.start_btn.config(state="normal")
        self.stop_btn.config(state="disabled")
        self.status.config(text=f"Запись сохранена:\n{self.current_output}")

    def on_close(self):
        if self.proc is not None:
            self.stop()
        self.destroy()


if __name__ == "__main__":
    app = MiniOBS()
    app.protocol("WM_DELETE_WINDOW", app.on_close)
    app.mainloop()
