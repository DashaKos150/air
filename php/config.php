<?php

$host = 'localhost';
$db   = 'j91655jq_mas';
$user = 'j91655jq_mas';
$pass = 'Dashkos150';

$mysqli = new mysqli($host, $user, $pass, $db);
$mysqli->set_charset('utf8mb4');

if ($mysqli->connect_error) {
    die(json_encode(['ok' => false, 'msg' => 'Ошибка подключения: ' . $mysqli->connect_error]));
}

function jsonResponse(array $data, int $code = 200): void {
    http_response_code($code);
    header('Content-Type: application/json; charset=utf-8');
    header('Access-Control-Allow-Origin: *');
    header('Access-Control-Allow-Methods: GET, POST, OPTIONS');
    header('Access-Control-Allow-Headers: Content-Type');
    echo json_encode($data, JSON_UNESCAPED_UNICODE | JSON_PRETTY_PRINT);
    exit;
}
