@echo off
cd /d "%~dp0"
where python >nul 2>nul || (echo Python bulunamadi. Python kurulup PATH'e eklenmeli. & pause & exit /b 1)
python -m pip install -r arayuz\requirements.txt -q
python arayuz\main.py
if errorlevel 1 pause
