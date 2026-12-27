@echo off
cd /d "%~dp0"
python -m pip install -r arayuz\requirements.txt -q
python arayuz\main.py
