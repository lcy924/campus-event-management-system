#!/bin/sh
# Runs after the production SQL initialization scripts on a brand-new volume.
# The application account keeps only DML privileges; schema changes use root.

if [ -z "${MYSQL_USER:-}" ] || [ "$MYSQL_USER" = "root" ]; then
  echo "MYSQL_USER must be a dedicated, non-root application account." >&2
  exit 1
fi

case "$MYSQL_USER" in
  *[![:alnum:]_]*)
    echo "MYSQL_USER may contain only letters, digits, and underscores." >&2
    exit 1
    ;;
esac

if [ "${#MYSQL_USER}" -gt 16 ]; then
  echo "MYSQL_USER must not exceed the MySQL 5.7 limit of 16 characters." >&2
  exit 1
fi

MYSQL_PWD="${MYSQL_ROOT_PASSWORD}" mysql --protocol=socket -uroot <<SQL
REVOKE ALL PRIVILEGES, GRANT OPTION FROM '${MYSQL_USER}'@'%';
GRANT SELECT, INSERT, UPDATE, DELETE ON \`campus_events\`.* TO '${MYSQL_USER}'@'%';
FLUSH PRIVILEGES;
SQL
