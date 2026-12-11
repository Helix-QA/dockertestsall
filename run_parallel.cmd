@echo off
setlocal EnableDelayedExpansion
cd /d "%~dp0"

rem ВАЖНО: файл сохранён в кодировке CP866 (OEM-866, родная для консоли Windows).
rem Не пересохраняйте его в UTF-8 и не добавляйте "chcp 65001": cmd с UTF-8
rem сбивается при чтении файла с кириллицей и выполняет строки "кусками".
rem Лог VA (он в UTF-8) выводится через PowerShell, чтобы кириллица читалась.

if not exist "dist\vanessa-automation\vanessa-automation.epf" goto :no_va

echo [1/4] Очистка и создание папок для логов...
docker compose down --remove-orphans > nul 2>&1
if exist "build" rmdir /s /q "build"
for %%t in (test1 test2) do (
    mkdir "build\%%t\allure"
    mkdir "build\%%t\junit"
    mkdir "build\%%t\out\allure\screenshots"
)

echo [2/4] Сборка образа 1С 8.5.1.1529...
docker compose build va-test-1
if errorlevel 1 goto :build_failed

echo [3/4] Параллельный запуск 2 тестов...
docker compose up

echo [4/4] Остановка контейнеров...
docker compose down --remove-orphans > nul 2>&1

set "TOTAL_RC=0"
call :show_result test1
call :show_result test2

echo.
if "%TOTAL_RC%"=="0" goto :all_ok
echo === ИТОГ: есть ошибки, смотрите логи выше и папку build ===
goto :finish

:all_ok
echo === ИТОГ: все тесты прошли успешно ===
goto :finish

:no_va
echo [ОШИБКА] Не найден dist\vanessa-automation\vanessa-automation.epf
echo Распакуйте релиз Vanessa Automation в папку dist\vanessa-automation
set "TOTAL_RC=1"
goto :finish

:build_failed
echo [ОШИБКА] Сборка образа завершилась с ошибкой, тесты не запускаются.
set "TOTAL_RC=1"
goto :finish

rem ---------------------------------------------------------------
rem Вывод лога и кода возврата одного теста. Параметр: test1 / test2
:show_result
echo.
echo === Лог выполнения %1 (va-execution.log) ===
if not exist "build\%1\va-execution.log" goto :no_log
powershell -NoProfile -Command "Get-Content -Encoding UTF8 -LiteralPath 'build\%1\va-execution.log'"
goto :check_rc
:no_log
echo [WARN] Файл build\%1\va-execution.log не создан
set "TOTAL_RC=1"

:check_rc
if not exist "build\%1\return_code.txt" goto :no_rc
set "VA_RC="
set /p VA_RC=<"build\%1\return_code.txt"
rem убираем пробелы и берём последний символ (защита от BOM в начале файла)
set "VA_RC=!VA_RC: =!"
set "VA_RC=!VA_RC:~-1!"
echo [INFO] Код возврата Vanessa Automation (%1): !VA_RC!
if not "!VA_RC!"=="0" set "TOTAL_RC=1"
goto :eof
:no_rc
echo [WARN] Файл build\%1\return_code.txt не создан
set "TOTAL_RC=1"
goto :eof

:finish
echo.
pause
exit /b %TOTAL_RC%
