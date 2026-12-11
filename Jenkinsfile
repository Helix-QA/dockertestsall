// =====================================================================
//  Наборы тестов Vanessa Automation. Один Jenkinsfile на все задачи.
//
//  Режим работы определяется по ИМЕНИ задачи Jenkins (не отображаемому):
//    * имя задачи = id набора (payments, clients, ...) -> задача одного
//      набора: своя история, свой тренд Allure, своё расписание;
//    * имя задачи = run-suites -> "пульт": галочками выбираете наборы,
//      он запускает задачи этих наборов и сразу завершается;
//    * любое другое имя (например, старая задача Docker) -> все отмеченные
//      галочками наборы выполняются в одной сборке.
//
//  Чтобы добавить новый набор:
//    1) создайте папку features/<id> и положите туда .feature-файлы;
//    2) добавьте строку в список SUITES ниже;
//    3) в Jenkins в папке с задачами наборов скопируйте любую задачу набора
//       с новым именем <id> (отображаемое имя - title).
//  id - только латиница/цифры (это имя папки, задачи, параметра и контейнера),
//  title - как набор называется в Jenkins.
// =====================================================================
def SUITES = [
    [id: 'payments',  title: 'Оплаты'],
    [id: 'clients',   title: 'Клиенты'],
    [id: 'contracts', title: 'Договоры'],
]

// Имя задачи-пульта
def LAUNCHER_JOB = 'run-suites'

// Образ и имя Windows-хоста с сервером 1С
def ONEC_IMAGE   = 'local/onec-vanessa:8.5.1.1529'
def WIN_HOSTNAME = 'DESKTOP-BIF25NH'
// Папка, где лежит dist/ (платформа 1С и Vanessa Automation). В git её нет,
// поэтому образ собирается из этой локальной папки, а не из workspace Jenkins.
def BUILD_CONTEXT = 'D:\\dockertestsall'
// У каждого набора свой постоянный VNC-порт по порядку в SUITES:
// первый - 5911, второй - 5912 и т.д. (5901/5902 заняты батником)
def VNC_BASE_PORT = 5910
def VNC_PORTS = [:]
SUITES.eachWithIndex { s, i -> VNC_PORTS[s.id] = VNC_BASE_PORT + i + 1 }

def REBUILD_PARAM = booleanParam(name: 'REBUILD_IMAGE', defaultValue: false,
    description: 'Принудительно пересобрать Docker-образ перед запуском тестов')
def suiteParams = SUITES.collect { s ->
    booleanParam(name: s.id.toUpperCase(), defaultValue: false,
                 description: "${s.title} (features/${s.id})")
}

def ownSuite = SUITES.find { it.id == env.JOB_BASE_NAME }

// ---------------------------------------------------------------------
//  Режим "пульт": запускает задачи выбранных наборов и не ждёт их
// ---------------------------------------------------------------------
if (env.JOB_BASE_NAME == LAUNCHER_JOB) {
    properties([
        buildDiscarder(logRotator(numToKeepStr: '50')),
        parameters([booleanParam(name: 'ALL', defaultValue: false,
                                 description: 'Запустить все наборы')] + suiteParams)
    ])
    def chosen = params.ALL ? SUITES : SUITES.findAll { s -> params[s.id.toUpperCase()] == true }
    if (chosen.isEmpty()) {
        currentBuild.displayName = "#${env.BUILD_NUMBER} ничего не выбрано"
        echo '[INFO] Не отмечено ни одного набора - запускать нечего'
        return
    }
    currentBuild.displayName = "#${env.BUILD_NUMBER} ${params.ALL ? 'Все наборы' : chosen.collect { it.title }.join(', ')}"
    chosen.each { s ->
        try {
            // задача набора лежит в той же папке Jenkins, что и пульт
            build(job: s.id, wait: false)
            echo "[INFO] Запущена задача набора: ${s.title} (${s.id})"
        } catch (e) {
            unstable("Не удалось запустить задачу '${s.id}' (${s.title}): создайте её в папке рядом с ${LAUNCHER_JOB}. ${e.message}")
        }
    }
    return
}

// ---------------------------------------------------------------------
//  Режим "задача одного набора" или "все отмеченные в одной сборке"
// ---------------------------------------------------------------------
if (ownSuite) {
    properties([
        disableConcurrentBuilds(),
        buildDiscarder(logRotator(numToKeepStr: '30', artifactNumToKeepStr: '10')),
        parameters([REBUILD_PARAM])
    ])
} else {
    properties([
        buildDiscarder(logRotator(numToKeepStr: '20', artifactNumToKeepStr: '10')),
        parameters(suiteParams + [REBUILD_PARAM])
    ])
}

// Префикс контейнеров ЭТОЙ сборки: va-job-<задача>-<номер сборки>-
// (у разных задач своя нумерация сборок, поэтому имя задачи обязательно)
def containerPrefix() {
    def jobTag = env.JOB_BASE_NAME.toLowerCase().replaceAll(/[^a-z0-9_.-]/, '_')
    return "va-job-${jobTag}-${env.BUILD_NUMBER}-"
}

// Имя запущенного контейнера этого набора из ЛЮБОЙ задачи и сборки (или null)
def findRunningSuiteContainer(String suiteId) {
    def names = bat(returnStdout: true, script: '@docker ps --format "{{.Names}}"').trim().readLines()
    return names.collect { it.trim() }.find { it ==~ /va-job-.+-\d+-${suiteId}/ }
}

// Запуск одного набора в своём контейнере
def runSuite(Map s, int vncPort, String image, String winHost) {
    def container = "${containerPrefix()}${s.id}"
    def ws = env.WORKSPACE

    def dockerRc = bat(returnStatus: true, script: """
        @echo off
        docker run --rm --name ${container} ^
            --add-host=${winHost}:host-gateway ^
            --shm-size=1g ^
            -p ${vncPort}:5900 ^
            -v "${ws}\\config:/workspace/config:ro" ^
            -v "${ws}\\features\\${s.id}:/workspace/features:ro" ^
            -v "${ws}\\build\\${s.id}:/workspace/build" ^
            -e DISPLAY=:99 ^
            -e WEBKIT_DISABLE_COMPOSITING_MODE=1 ^
            -e LIBGL_ALWAYS_SOFTWARE=1 ^
            ${image} ^
            vrunner vanessa --settings /workspace/config/vrunner.json
    """)

    def logFile = "build/${s.id}/va-execution.log"
    if (fileExists(logFile)) {
        echo "=== Лог выполнения: ${s.title} ===\n" + readFile(file: logFile, encoding: 'UTF-8')
    } else {
        echo "[WARN] ${s.title}: файл ${logFile} не создан"
    }

    // VA пишет код возврата в UTF-8 с BOM: 0 - успех, иначе ошибка
    def rcFile = "build/${s.id}/return_code.txt"
    if (!fileExists(rcFile)) {
        error("${s.title}: файл return_code.txt не создан (код docker run: ${dockerRc})")
    }
    def vaRc = readFile(file: rcFile, encoding: 'UTF-8').replace('\uFEFF', '').trim()
    echo "[INFO] ${s.title}: код возврата Vanessa Automation = ${vaRc}"
    if (vaRc != '0') {
        error("${s.title}: есть упавшие сценарии (код ${vaRc})")
    }
}

timeout(time: 60, unit: 'MINUTES') {
    node {
        def selected
        if (ownSuite) {
            // задача одного набора: набор определяется именем задачи
            selected = [ownSuite]
        } else {
            // наборы отмечены галочками; если не отмечено ни одного - все
            selected = SUITES.findAll { s -> params[s.id.toUpperCase()] == true }
            if (selected.isEmpty()) {
                echo '[INFO] Наборы не выбраны - запускаются все'
                selected = SUITES
            }
            // Имя сборки в списке Builds: "#38 Оплаты, Клиенты"
            def titles = selected.collect { it.title }.join(', ')
            currentBuild.displayName = "#${env.BUILD_NUMBER} ${selected.size() == SUITES.size() ? 'Все наборы' : titles}"
        }
        echo "[INFO] Наборы к запуску: ${selected.collect { it.title }.join(', ')}"

        try {
            stage('Подготовка окружения') {
                checkout scm
                // Чистим только свой workspace; чужие контейнеры не трогаем -
                // в это время могут идти другие сборки
                bat '''
                    @echo off
                    if exist "build" rmdir /s /q "build"
                    exit /b 0
                '''
                selected.each { s ->
                    bat """
                        @echo off
                        mkdir "build\\${s.id}\\allure"
                        mkdir "build\\${s.id}\\junit"
                        mkdir "build\\${s.id}\\out\\allure\\screenshots"
                    """
                }
            }

            stage('Проверка / сборка Docker-образа') {
                // Docker Desktop должен быть запущен (он стартует только после входа
                // пользователя в Windows, а служба Jenkins - сразу при загрузке)
                if (bat(returnStatus: true, script: '@docker info > nul 2>&1') != 0) {
                    error('Docker не запущен: запустите Docker Desktop и повторите сборку')
                }
                def imageMissing = bat(returnStatus: true,
                    script: "@docker image inspect ${ONEC_IMAGE} > nul 2>&1") != 0
                if (params.REBUILD_IMAGE || imageMissing) {
                    echo "[INFO] Сборка образа ${ONEC_IMAGE} из ${BUILD_CONTEXT}"
                    bat "docker build -t ${ONEC_IMAGE} -f \"%WORKSPACE%\\Dockerfile\" \"${BUILD_CONTEXT}\""
                } else {
                    echo "[INFO] Образ ${ONEC_IMAGE} уже есть, сборка пропущена"
                }
            }

            stage('Тесты') {
                def branches = [:]
                selected.each { s ->
                    def vncPort = VNC_PORTS[s.id]
                    branches[s.title] = {
                        stage(s.title) {
                            def hasFeatures = bat(returnStatus: true,
                                script: "@dir /s /b \"features\\${s.id}\\*.feature\" > nul 2>&1") == 0
                            if (!hasFeatures) {
                                echo "[WARN] ${s.title}: в features/${s.id} нет .feature-файлов, набор пропущен"
                                return
                            }
                            echo "[INFO] ${s.title}: контейнер ${containerPrefix()}${s.id}, VNC localhost:${vncPort}"
                            catchError(buildResult: 'UNSTABLE', stageResult: 'FAILURE') {
                                def busy = findRunningSuiteContainer(s.id)
                                if (busy) {
                                    error("${s.title}: набор уже выполняется в другой сборке (контейнер ${busy}), дождитесь её окончания")
                                }
                                runSuite(s, vncPort, ONEC_IMAGE, WIN_HOSTNAME)
                            }
                        }
                    }
                }
                parallel branches
            }
        } finally {
            // Удаляем только контейнеры ЭТОЙ сборки (например, если её прервали)
            bat(returnStatus: true, script: """
                @echo off
                for /f "tokens=*" %%i in ('docker ps -aq --filter "name=${containerPrefix()}"') do docker rm -f %%i > nul 2>&1
                exit /b 0
            """)

            archiveArtifacts(artifacts: 'build/**/*.log, build/**/return_code.txt',
                             allowEmptyArchive: true)
            junit(testResults: 'build/**/junit/*.xml', allowEmptyResults: true)
            allure(includeProperties: false, jdk: '', reportBuildPolicy: 'ALWAYS',
                   results: selected.collect { s -> [path: "build/${s.id}/allure"] })
        }
    }
}
