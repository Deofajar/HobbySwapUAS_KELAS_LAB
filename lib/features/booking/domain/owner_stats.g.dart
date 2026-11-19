// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'owner_stats.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_RingkasanSewa _$RingkasanSewaFromJson(Map<String, dynamic> json) =>
    _RingkasanSewa(
      jumlahMenyewa: (json['jumlahMenyewa'] as num?)?.toInt() ?? 0,
      jumlahMenyewakan: (json['jumlahMenyewakan'] as num?)?.toInt() ?? 0,
      jumlahBarter: (json['jumlahBarter'] as num?)?.toInt() ?? 0,
      pengajuanMenunggu: (json['pengajuanMenunggu'] as num?)?.toInt() ?? 0,
      pendapatanBulanIni: (json['pendapatanBulanIni'] as num?)?.toInt() ?? 0,
      jumlahDisewakan: (json['jumlahDisewakan'] as num?)?.toInt() ?? 0,
    );

Map<String, dynamic> _$RingkasanSewaToJson(_RingkasanSewa instance) =>
    <String, dynamic>{
      'jumlahMenyewa': instance.jumlahMenyewa,
      'jumlahMenyewakan': instance.jumlahMenyewakan,
      'jumlahBarter': instance.jumlahBarter,
      'pengajuanMenunggu': instance.pengajuanMenunggu,
      'pendapatanBulanIni': instance.pendapatanBulanIni,
      'jumlahDisewakan': instance.jumlahDisewakan,
    };
