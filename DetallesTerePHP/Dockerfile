# PHP 8.2 + Apache para desarrollo local con Docker.
FROM php:8.2-apache

RUN docker-php-ext-install mbstring pdo_mysql \
    && a2enmod rewrite headers \
    && printf '%s\n' \
        '<VirtualHost *:80>' \
        '    ServerName localhost' \
        '    DocumentRoot /var/www/html/public' \
        '    <Directory /var/www/html/public>' \
        '        Options -Indexes -MultiViews' \
        '        AllowOverride All' \
        '        Require all granted' \
        '    </Directory>' \
        '    ErrorLog /proc/self/fd/2' \
        '    CustomLog /proc/self/fd/1 combined' \
        '</VirtualHost>' \
        > /etc/apache2/sites-available/000-default.conf

WORKDIR /var/www/html
COPY . .

RUN mkdir -p var/log \
    && chown -R www-data:www-data /var/www/html

ENV APP_PRODUCTION=true \
    COOKIE_SECURE=false \
    APP_TIMEZONE=America/Lima

EXPOSE 80

CMD ["apache2-foreground"]
