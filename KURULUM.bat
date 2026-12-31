@echo off
cd /d "%~dp0"
where python >nul 2>nul || (echo Python bulunamadi. Python kurulup PATH'e eklenmeli. & pause & exit /b 1)
python -m pip install pyodbc -q
python tools\kurulum.py
pause
