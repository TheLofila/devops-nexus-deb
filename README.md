# syspulse

Практическая работа №5. Утилита выводит версию Go, CPU, число goroutines, uptime, loadavg и meminfo. Версия пакета берётся из main.go.

1. Запустите Nexus командой `docker compose up -d`. HTTP доступен только на Windows-адресе `127.0.0.1:8081`.
2. В Nexus создайте hosted APT `syspulse` с distribution `stable`, политикой `Allow redeploy` и учебным ключом подписи. Nexus публикует компонент `main`. Роль deployer должна иметь nx-component-upload и права browse, read, add и edit для этого репозитория. Закрытый ключ хранится на хосте, проверочный keyring находится в `ci/`.
3. Для запуска CI в разрешённом приватном репозитории настройте `NEXUS_HOST`, `NEXUS_USER`, `NEXUS_PASSWORD` и Windows-раннер с меткой `romanov-practice05`. Выполните push в `release` либо Run workflow. Для опубликованной работы используйте ссылки истории Actions.

Go и Debian-инструменты запускаются в одном фиксированном образе Go 1.21.13. Контейнер установки использует чистый Ubuntu 22.04 и выделенную сеть Compose. Из файлов сборки он получает только код проверки и открытый keyring. Подпись Release проверяет APT и отдельно gpgv. HTTP используется на loopback и в выделенной Docker-сети. Перед повторной публикацией сверяется SHA-256 версии в Nexus.

Документация Sonatype: [APT repositories](https://help.sonatype.com/en/apt-repositories.html), [Components API](https://help.sonatype.com/en/components-api.html).
