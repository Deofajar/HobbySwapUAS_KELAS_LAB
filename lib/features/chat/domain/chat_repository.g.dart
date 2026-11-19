// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'chat_repository.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

ChatThreadView _$ChatThreadViewFromJson(Map<String, dynamic> json) =>
    ChatThreadView(
      thread: ChatThread.fromJson(json['thread'] as Map<String, dynamic>),
      viewerId: json['viewerId'] as String,
      lawan: PublicUser.fromJson(json['lawan'] as Map<String, dynamic>),
      item: Item.fromJson(json['item'] as Map<String, dynamic>),
      booking: json['booking'] == null
          ? null
          : Booking.fromJson(json['booking'] as Map<String, dynamic>),
      itemTawaran: json['itemTawaran'] == null
          ? null
          : Item.fromJson(json['itemTawaran'] as Map<String, dynamic>),
      terakhir: json['terakhir'] == null
          ? null
          : ChatMessage.fromJson(json['terakhir'] as Map<String, dynamic>),
    );

Map<String, dynamic> _$ChatThreadViewToJson(ChatThreadView instance) =>
    <String, dynamic>{
      'thread': instance.thread.toJson(),
      'viewerId': instance.viewerId,
      'lawan': instance.lawan.toJson(),
      'item': instance.item.toJson(),
      'booking': instance.booking?.toJson(),
      'itemTawaran': instance.itemTawaran?.toJson(),
      'terakhir': instance.terakhir?.toJson(),
    };
