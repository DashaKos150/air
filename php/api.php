<?php

require_once __DIR__ . '/config.php';

if ($_SERVER['REQUEST_METHOD'] === 'OPTIONS') {
    header('Access-Control-Allow-Origin: *');
    header('Access-Control-Allow-Methods: GET, POST, OPTIONS');
    header('Access-Control-Allow-Headers: Content-Type');
    exit(0);
}

$action = $_GET['action'] ?? '';
$body   = json_decode(file_get_contents('php://input'), true) ?? [];


function fetchAll($result): array {
    $rows = [];
    while ($row = $result->fetch_assoc()) {
        $rows[] = $row;
    }
    return $rows;
}

try {
    global $mysqli;

    switch ($action) {

     
        case 'cities':
            $result = $mysqli->query("SELECT id, name, country, iata_code FROM cities ORDER BY name");
            jsonResponse(['ok' => true, 'data' => fetchAll($result)]);

    
        case 'search_flights':
            $origin = strtoupper(trim($_GET['origin'] ?? ''));
            $dest   = strtoupper(trim($_GET['dest']   ?? ''));
            $date   = $_GET['date']  ?? date('Y-m-d');
            $cls    = $_GET['class'] ?? '';

            if (!$origin || !$dest) jsonResponse(['ok' => false, 'msg' => 'Укажите маршрут'], 400);

            $clsParam = $cls ?: null;
            $stmt = $mysqli->prepare("CALL sp_search_flights(?,?,?,?)");
            $stmt->bind_param('ssss', $origin, $dest, $date, $clsParam);
            $stmt->execute();
            $result = $stmt->get_result();
            $flights = fetchAll($result);
            $stmt->close();
            jsonResponse(['ok' => true, 'data' => $flights]);

        
        case 'flight':
            $id = (int)($_GET['id'] ?? 0);
            if (!$id) jsonResponse(['ok' => false, 'msg' => 'id required'], 400);

            $stmt = $mysqli->prepare(
                "SELECT vf.*, va.economy_available, va.business_available
                 FROM vw_flights_full vf
                 JOIN vw_available_seats va ON va.flight_id = vf.id
                 WHERE vf.id = ?"
            );
            $stmt->bind_param('i', $id);
            $stmt->execute();
            $flight = $stmt->get_result()->fetch_assoc();
            $stmt->close();
            if (!$flight) jsonResponse(['ok' => false, 'msg' => 'Рейс не найден'], 404);
            jsonResponse(['ok' => true, 'data' => $flight]);

        
        case 'categories':
            $result = $mysqli->query("SELECT id, name, description, discount_pct FROM passenger_categories ORDER BY discount_pct");
            jsonResponse(['ok' => true, 'data' => fetchAll($result)]);

       
        case 'register_passenger':
            $required = ['first_name', 'last_name', 'email', 'passport_no', 'birth_date'];
            foreach ($required as $f) {
                if (empty($body[$f])) jsonResponse(['ok' => false, 'msg' => "Поле '$f' обязательно"], 400);
            }

            $email = $mysqli->real_escape_string($body['email']);
            $chk = $mysqli->query("SELECT id FROM passengers WHERE email='$email'");
            if ($chk->fetch_assoc()) jsonResponse(['ok' => false, 'msg' => 'Email уже зарегистрирован'], 409);

            $stmt = $mysqli->prepare(
                "INSERT INTO passengers (first_name, last_name, email, phone, passport_no, birth_date, category_id)
                 VALUES (?, ?, ?, ?, ?, ?, ?)"
            );
            $categoryId = $body['category_id'] ?? null;
            $phone      = $body['phone'] ?? null;
            $stmt->bind_param(
                'ssssssi',
                $body['first_name'], $body['last_name'],
                $body['email'],      $phone,
                $body['passport_no'],$body['birth_date'],
                $categoryId
            );
            $stmt->execute();
            $newId = $mysqli->insert_id;
            $stmt->close();
            jsonResponse(['ok' => true, 'id' => (int)$newId, 'msg' => 'Пассажир зарегистрирован']);

        
        case 'create_booking':
            foreach (['passenger_id', 'flight_id', 'seat_class'] as $f) {
                if (empty($body[$f])) jsonResponse(['ok' => false, 'msg' => "Поле '$f' обязательно"], 400);
            }

            $passengerId  = (int)$body['passenger_id'];
            $flightId     = (int)$body['flight_id'];
            $seatClass    = $body['seat_class'];
            $promoCode    = $body['promo_code'] ?? '';

            $stmt = $mysqli->prepare("CALL sp_create_booking(?,?,?,?,@ref,@price,@msg)");
            $stmt->bind_param('iiss', $passengerId, $flightId, $seatClass, $promoCode);
            $stmt->execute();
            $stmt->close();
            $mysqli->next_result(); 

            $result = $mysqli->query("SELECT @ref AS booking_ref, @price AS final_price, @msg AS msg");
            $row = $result->fetch_assoc();

            if (!$row['booking_ref']) {
                jsonResponse(['ok' => false, 'msg' => $row['msg'] ?? 'Ошибка бронирования'], 400);
            }

            $ref        = $mysqli->real_escape_string($row['booking_ref']);
            $price      = (float)$row['final_price'];
            $method     = $mysqli->real_escape_string($body['payment_method'] ?? 'card');

            $mysqli->query(
                "INSERT INTO payments (booking_id, amount, method, status)
                 VALUES ((SELECT id FROM bookings WHERE booking_ref='$ref'), $price, '$method', 'completed')"
            );

            jsonResponse([
                'ok'          => true,
                'booking_ref' => $row['booking_ref'],
                'final_price' => $price,
                'msg'         => $row['msg']
            ]);

       
        case 'booking':
            $ref = strtoupper(trim($_GET['ref'] ?? ''));
            if (!$ref) jsonResponse(['ok' => false, 'msg' => 'ref required'], 400);

            $stmt = $mysqli->prepare("SELECT * FROM vw_bookings_full WHERE booking_ref = ?");
            $stmt->bind_param('s', $ref);
            $stmt->execute();
            $booking = $stmt->get_result()->fetch_assoc();
            $stmt->close();
            if (!$booking) jsonResponse(['ok' => false, 'msg' => 'Бронирование не найдено'], 404);
            jsonResponse(['ok' => true, 'data' => $booking]);

        
        case 'cancel_booking':
            $ref = strtoupper(trim($body['booking_ref'] ?? ''));
            if (!$ref) jsonResponse(['ok' => false, 'msg' => 'booking_ref required'], 400);

            $stmt = $mysqli->prepare("CALL sp_cancel_booking(?,@msg)");
            $stmt->bind_param('s', $ref);
            $stmt->execute();
            $stmt->close();
            $mysqli->next_result();

            $result = $mysqli->query("SELECT @msg AS msg");
            $row = $result->fetch_assoc();
            jsonResponse(['ok' => true, 'msg' => $row['msg']]);

        
        case 'validate_promo':
            $code = strtoupper(trim($_GET['code'] ?? ''));
            if (!$code) jsonResponse(['ok' => false, 'msg' => 'code required'], 400);

            $stmt = $mysqli->prepare(
                "SELECT discount_pct FROM promo_codes
                 WHERE code = ? AND is_active = 1
                   AND CURDATE() BETWEEN valid_from AND valid_to
                   AND used_count < max_uses"
            );
            $stmt->bind_param('s', $code);
            $stmt->execute();
            $promo = $stmt->get_result()->fetch_assoc();
            $stmt->close();

            if (!$promo) jsonResponse(['ok' => false, 'msg' => 'Промокод недействителен']);
            jsonResponse([
                'ok'           => true,
                'discount_pct' => (float)$promo['discount_pct'],
                'msg'          => "Скидка {$promo['discount_pct']}% применена"
            ]);

        
        case 'schedule':
            $result = $mysqli->query(
                "SELECT vf.*, va.economy_available, va.business_available
                 FROM vw_flights_full vf
                 JOIN vw_available_seats va ON va.flight_id = vf.id
                 WHERE vf.departure_time >= NOW()
                   AND vf.status IN ('scheduled','boarding')
                 ORDER BY vf.departure_time LIMIT 50"
            );
            jsonResponse(['ok' => true, 'data' => fetchAll($result)]);

       
        case 'stats':
            $stats = [];
            $stats['total_flights']    = (int)$mysqli->query("SELECT COUNT(*) FROM flights WHERE status='scheduled'")->fetch_row()[0];
            $stats['total_cities']     = (int)$mysqli->query("SELECT COUNT(*) FROM cities")->fetch_row()[0];
            $stats['total_bookings']   = (int)$mysqli->query("SELECT COUNT(*) FROM bookings WHERE status='confirmed'")->fetch_row()[0];
            $stats['total_passengers'] = (int)$mysqli->query("SELECT COUNT(*) FROM passengers")->fetch_row()[0];
            jsonResponse(['ok' => true, 'data' => $stats]);

        default:
            jsonResponse(['ok' => false, 'msg' => 'Unknown action'], 404);
    }

} catch (Throwable $e) {
    jsonResponse(['ok' => false, 'msg' => $e->getMessage()], 500);
}
