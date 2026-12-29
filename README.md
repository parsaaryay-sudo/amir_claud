<div dir="rtl">

# هسته حسابداری — فاز ۱
مبالغ: ریال (عدد صحیح). مقدار کالا: هزارم واحد. قیمت: برای هر واحد. زمان: UTC.

## اجرا
نصب Dart (روی لینوکس بسته libsqlite3-dev هم لازم است؛ روی ویندوز فایل sqlite3.dll):

    flutter pub get
    flutter analyze
    flutter test

## GitHub
یک مخزن خالی بسازید، سپس:

    git init && git add . && git commit -m "phase 1"
    git branch -M main
    git remote add origin <آدرس مخزن>
    git push -u origin main

نتیجه تست‌ها در برگه Actions دیده می‌شود. APK در بخش Artifacts همان اجرا دانلود می‌شود.

## امضای ثابت (پیش از ثبت اطلاعات واقعی)
بدون آن، نسخه جدید روی نسخه قبلی نصب نمی‌شود و حذف برنامه اطلاعات را پاک می‌کند.

    keytool -genkeypair -keystore debug.keystore -alias androiddebugkey -storepass android -keypass android -keyalg RSA -validity 10000 -dname "CN=acc"
    base64 -w0 debug.keystore

خروجی را در Settings > Secrets and variables > Actions با نام KEYSTORE_BASE64 ذخیره کنید. این فایل را در مخزن قرار ندهید.
</div>
