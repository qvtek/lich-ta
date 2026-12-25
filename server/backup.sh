#!/bin/sh
# Ghi ra file tạm rồi mới đổi tên, để bản dở dang không bị tưởng là bản tốt.
set -e
umask 077
cd /backups
file="lichta-$(date +%Y%m%d-%H%M%S).dump"
pg_dump -Fc -f dang-ghi.tmp lichta
mv dang-ghi.tmp "$file"
echo "Đã sao lưu: $file"
# Chỉ dọn sau khi có bản mới, nên máy hỏng lâu ngày vẫn còn bản cũ.
ls -1 lichta-*.dump | sort -r | tail -n +15 | xargs -r rm --
