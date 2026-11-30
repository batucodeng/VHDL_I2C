VHDL I2C Master

Temel Özellikler

Parametrik Saat Yapısı: CLK_FREQ ve I2C_FREQ 100_000 Hz  generic parametreleri üzerinden farklı FPGA kartlarına uyarlanabilir.
4 Fazlı Zamanlama Üreteci (`400 kHz` Tick): Her bir I2C saat periyodu 4 eşit çeyrek faza phase 0-3 bölünerek SDA Setup/Hold süreleri ile START/STOP koşulları protokol kurallarına uygun şekilde üretilir.
Open-Drain Sürüş: sda ve scl hatları inout port olarak tanımlanmıştır. Master hattı yalnızca 0 seviyesine çeker; 1 seviyesi için pini yüksek empedans (`'Z'`) moduna bırakarak dış pull-up dirençlerinin hattı yükseltmesine izin verir.
Tek Byte Okuma Yazma ve ACK Kontrolü: 7-bit Slave adresleme, R/W yön kontrolü, 9. saat darbesinde Slave ACK NACK doğrulaması ve hata bayrağı 8ack_error) desteği sunar.
