// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'laporan_repository.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

LaporanView _$LaporanViewFromJson(Map<String, dynamic> json) => LaporanView(
  laporan: Laporan.fromJson(json['laporan'] as Map<String, dynamic>),
  viewerId: json['viewerId'] as String,
  pelapor: PublicUser.fromJson(json['pelapor'] as Map<String, dynamic>),
  terlapor: PublicUser.fromJson(json['terlapor'] as Map<String, dynamic>),
  item: json['item'] == null
      ? null
      : Item.fromJson(json['item'] as Map<String, dynamic>),
);

Map<String, dynamic> _$LaporanViewToJson(LaporanView instance) =>
    <String, dynamic>{
      'laporan': instance.laporan.toJson(),
      'viewerId': instance.viewerId,
      'pelapor': instance.pelapor.toJson(),
      'terlapor': instance.terlapor.toJson(),
      'item': instance.item?.toJson(),
    };
