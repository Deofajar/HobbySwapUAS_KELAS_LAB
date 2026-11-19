// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'owner_stats.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$RingkasanSewa {

/// Sewa selesai sebagai penyewa (tanpa barter).
 int get jumlahMenyewa;/// Sewa selesai atas barang sendiri (tanpa barter).
 int get jumlahMenyewakan;/// Barter selesai, sebagai pengaju maupun pemilik.
 int get jumlahBarter;/// Pengajuan masuk yang menunggu jawaban.
 int get pengajuanMenunggu; int get pendapatanBulanIni;/// Semua sewa selesai atas barang sendiri, termasuk barter.
 int get jumlahDisewakan;
/// Create a copy of RingkasanSewa
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$RingkasanSewaCopyWith<RingkasanSewa> get copyWith => _$RingkasanSewaCopyWithImpl<RingkasanSewa>(this as RingkasanSewa, _$identity);

  /// Serializes this RingkasanSewa to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as RingkasanSewa;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is RingkasanSewa&&(identical(other.jumlahMenyewa, _this.jumlahMenyewa) || other.jumlahMenyewa == _this.jumlahMenyewa)&&(identical(other.jumlahMenyewakan, _this.jumlahMenyewakan) || other.jumlahMenyewakan == _this.jumlahMenyewakan)&&(identical(other.jumlahBarter, _this.jumlahBarter) || other.jumlahBarter == _this.jumlahBarter)&&(identical(other.pengajuanMenunggu, _this.pengajuanMenunggu) || other.pengajuanMenunggu == _this.pengajuanMenunggu)&&(identical(other.pendapatanBulanIni, _this.pendapatanBulanIni) || other.pendapatanBulanIni == _this.pendapatanBulanIni)&&(identical(other.jumlahDisewakan, _this.jumlahDisewakan) || other.jumlahDisewakan == _this.jumlahDisewakan));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as RingkasanSewa;
  return Object.hash(runtimeType,_this.jumlahMenyewa,_this.jumlahMenyewakan,_this.jumlahBarter,_this.pengajuanMenunggu,_this.pendapatanBulanIni,_this.jumlahDisewakan);
}

@override
String toString() {
  final _this = this as RingkasanSewa;
  return 'RingkasanSewa(jumlahMenyewa: ${_this.jumlahMenyewa}, jumlahMenyewakan: ${_this.jumlahMenyewakan}, jumlahBarter: ${_this.jumlahBarter}, pengajuanMenunggu: ${_this.pengajuanMenunggu}, pendapatanBulanIni: ${_this.pendapatanBulanIni}, jumlahDisewakan: ${_this.jumlahDisewakan})';
}


}

/// @nodoc
abstract mixin class $RingkasanSewaCopyWith<$Res>  {
  factory $RingkasanSewaCopyWith(RingkasanSewa value, $Res Function(RingkasanSewa) _then) = _$RingkasanSewaCopyWithImpl;
@useResult
$Res call({
 int jumlahMenyewa, int jumlahMenyewakan, int jumlahBarter, int pengajuanMenunggu, int pendapatanBulanIni, int jumlahDisewakan
});




}
/// @nodoc
class _$RingkasanSewaCopyWithImpl<$Res>
    implements $RingkasanSewaCopyWith<$Res> {
  _$RingkasanSewaCopyWithImpl(this._self, this._then);

  final RingkasanSewa _self;
  final $Res Function(RingkasanSewa) _then;

/// Create a copy of RingkasanSewa
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? jumlahMenyewa = null,Object? jumlahMenyewakan = null,Object? jumlahBarter = null,Object? pengajuanMenunggu = null,Object? pendapatanBulanIni = null,Object? jumlahDisewakan = null,}) {
  return _then(RingkasanSewa(
jumlahMenyewa: null == jumlahMenyewa ? _self.jumlahMenyewa : jumlahMenyewa // ignore: cast_nullable_to_non_nullable
as int,jumlahMenyewakan: null == jumlahMenyewakan ? _self.jumlahMenyewakan : jumlahMenyewakan // ignore: cast_nullable_to_non_nullable
as int,jumlahBarter: null == jumlahBarter ? _self.jumlahBarter : jumlahBarter // ignore: cast_nullable_to_non_nullable
as int,pengajuanMenunggu: null == pengajuanMenunggu ? _self.pengajuanMenunggu : pengajuanMenunggu // ignore: cast_nullable_to_non_nullable
as int,pendapatanBulanIni: null == pendapatanBulanIni ? _self.pendapatanBulanIni : pendapatanBulanIni // ignore: cast_nullable_to_non_nullable
as int,jumlahDisewakan: null == jumlahDisewakan ? _self.jumlahDisewakan : jumlahDisewakan // ignore: cast_nullable_to_non_nullable
as int,
  ));
}

}


/// Adds pattern-matching-related methods to [RingkasanSewa].
extension RingkasanSewaPatterns on RingkasanSewa {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _RingkasanSewa value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _RingkasanSewa() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _RingkasanSewa value)  $default,){
final _that = this;
switch (_that) {
case _RingkasanSewa():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _RingkasanSewa value)?  $default,){
final _that = this;
switch (_that) {
case _RingkasanSewa() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( int jumlahMenyewa,  int jumlahMenyewakan,  int jumlahBarter,  int pengajuanMenunggu,  int pendapatanBulanIni,  int jumlahDisewakan)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _RingkasanSewa() when $default != null:
return $default(_that.jumlahMenyewa,_that.jumlahMenyewakan,_that.jumlahBarter,_that.pengajuanMenunggu,_that.pendapatanBulanIni,_that.jumlahDisewakan);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( int jumlahMenyewa,  int jumlahMenyewakan,  int jumlahBarter,  int pengajuanMenunggu,  int pendapatanBulanIni,  int jumlahDisewakan)  $default,) {final _that = this;
switch (_that) {
case _RingkasanSewa():
return $default(_that.jumlahMenyewa,_that.jumlahMenyewakan,_that.jumlahBarter,_that.pengajuanMenunggu,_that.pendapatanBulanIni,_that.jumlahDisewakan);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( int jumlahMenyewa,  int jumlahMenyewakan,  int jumlahBarter,  int pengajuanMenunggu,  int pendapatanBulanIni,  int jumlahDisewakan)?  $default,) {final _that = this;
switch (_that) {
case _RingkasanSewa() when $default != null:
return $default(_that.jumlahMenyewa,_that.jumlahMenyewakan,_that.jumlahBarter,_that.pengajuanMenunggu,_that.pendapatanBulanIni,_that.jumlahDisewakan);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _RingkasanSewa extends RingkasanSewa {
  const _RingkasanSewa({this.jumlahMenyewa = 0, this.jumlahMenyewakan = 0, this.jumlahBarter = 0, this.pengajuanMenunggu = 0, this.pendapatanBulanIni = 0, this.jumlahDisewakan = 0}): super._();
  factory _RingkasanSewa.fromJson(Map<String, dynamic> json) => _$RingkasanSewaFromJson(json);

/// Sewa selesai sebagai penyewa (tanpa barter).
@override@JsonKey() final  int jumlahMenyewa;
/// Sewa selesai atas barang sendiri (tanpa barter).
@override@JsonKey() final  int jumlahMenyewakan;
/// Barter selesai, sebagai pengaju maupun pemilik.
@override@JsonKey() final  int jumlahBarter;
/// Pengajuan masuk yang menunggu jawaban.
@override@JsonKey() final  int pengajuanMenunggu;
@override@JsonKey() final  int pendapatanBulanIni;
/// Semua sewa selesai atas barang sendiri, termasuk barter.
@override@JsonKey() final  int jumlahDisewakan;

/// Create a copy of RingkasanSewa
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$RingkasanSewaCopyWith<_RingkasanSewa> get copyWith => __$RingkasanSewaCopyWithImpl<_RingkasanSewa>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$RingkasanSewaToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _RingkasanSewa&&(identical(other.jumlahMenyewa, jumlahMenyewa) || other.jumlahMenyewa == jumlahMenyewa)&&(identical(other.jumlahMenyewakan, jumlahMenyewakan) || other.jumlahMenyewakan == jumlahMenyewakan)&&(identical(other.jumlahBarter, jumlahBarter) || other.jumlahBarter == jumlahBarter)&&(identical(other.pengajuanMenunggu, pengajuanMenunggu) || other.pengajuanMenunggu == pengajuanMenunggu)&&(identical(other.pendapatanBulanIni, pendapatanBulanIni) || other.pendapatanBulanIni == pendapatanBulanIni)&&(identical(other.jumlahDisewakan, jumlahDisewakan) || other.jumlahDisewakan == jumlahDisewakan));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,jumlahMenyewa,jumlahMenyewakan,jumlahBarter,pengajuanMenunggu,pendapatanBulanIni,jumlahDisewakan);
}

@override
String toString() {
    return 'RingkasanSewa(jumlahMenyewa: $jumlahMenyewa, jumlahMenyewakan: $jumlahMenyewakan, jumlahBarter: $jumlahBarter, pengajuanMenunggu: $pengajuanMenunggu, pendapatanBulanIni: $pendapatanBulanIni, jumlahDisewakan: $jumlahDisewakan)';
}


}

/// @nodoc
abstract mixin class _$RingkasanSewaCopyWith<$Res> implements $RingkasanSewaCopyWith<$Res> {
  factory _$RingkasanSewaCopyWith(_RingkasanSewa value, $Res Function(_RingkasanSewa) _then) = __$RingkasanSewaCopyWithImpl;
@override @useResult
$Res call({
 int jumlahMenyewa, int jumlahMenyewakan, int jumlahBarter, int pengajuanMenunggu, int pendapatanBulanIni, int jumlahDisewakan
});




}
/// @nodoc
class __$RingkasanSewaCopyWithImpl<$Res>
    implements _$RingkasanSewaCopyWith<$Res> {
  __$RingkasanSewaCopyWithImpl(this._self, this._then);

  final _RingkasanSewa _self;
  final $Res Function(_RingkasanSewa) _then;

/// Create a copy of RingkasanSewa
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? jumlahMenyewa = null,Object? jumlahMenyewakan = null,Object? jumlahBarter = null,Object? pengajuanMenunggu = null,Object? pendapatanBulanIni = null,Object? jumlahDisewakan = null,}) {
  return _then(_RingkasanSewa(
jumlahMenyewa: null == jumlahMenyewa ? _self.jumlahMenyewa : jumlahMenyewa // ignore: cast_nullable_to_non_nullable
as int,jumlahMenyewakan: null == jumlahMenyewakan ? _self.jumlahMenyewakan : jumlahMenyewakan // ignore: cast_nullable_to_non_nullable
as int,jumlahBarter: null == jumlahBarter ? _self.jumlahBarter : jumlahBarter // ignore: cast_nullable_to_non_nullable
as int,pengajuanMenunggu: null == pengajuanMenunggu ? _self.pengajuanMenunggu : pengajuanMenunggu // ignore: cast_nullable_to_non_nullable
as int,pendapatanBulanIni: null == pendapatanBulanIni ? _self.pendapatanBulanIni : pendapatanBulanIni // ignore: cast_nullable_to_non_nullable
as int,jumlahDisewakan: null == jumlahDisewakan ? _self.jumlahDisewakan : jumlahDisewakan // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}

// dart format on
