<div dir="rtl">

# هسته حسابداری — فاز ۱
مبالغ: ریال (عدد صحیح). مقدار کالا: هزارم واحد. قیمت: برای هر واحد. زمان: UTC.

## اجرا
نصب Dart (روی لینوکس بسته libsqlite3-dev هم لازم است؛ روی ویندوز فایل sqlite3.dll):

    dart pub get
    dart analyze
    dart test

## GitHub
یک مخزن خالی بسازید، سپس:

    git init && git add . && git commit -m "phase 1"
    git branch -M main
    git remote add origin <آدرس مخزن>
    git push -u origin main

نتیجه تست‌ها در برگه Actions دیده می‌شود. در این فاز APK ساخته نمی‌شود.

## فازهای بعد
۲) رابط Flutter فارسی، تقویم شمسی، ورود کاربران، ساخت APK
۳) انبارها، برگشت‌ها، پیش‌فاکتور، چک‌ها
۴) گزارش‌ها، PDF، Excel
</div>
