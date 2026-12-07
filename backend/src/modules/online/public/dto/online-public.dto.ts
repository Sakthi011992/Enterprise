import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { Type } from 'class-transformer';
import { ArrayMaxSize, ArrayMinSize, IsArray, IsBoolean, IsIn, IsInt, IsOptional, IsString, Max, MaxLength, Min, ValidateNested } from 'class-validator';

// Phone, name and pincode checks are done in the service with the stable codes of PLAN 2.7 (PHONE_INVALID, ...).

export class CartItemDto {
  @ApiProperty() @IsString() @MaxLength(64) productId: string;
  @ApiPropertyOptional() @IsOptional() @IsString() @MaxLength(64) variantId?: string | null;
  @ApiProperty() @IsInt() @Min(1) @Max(50) qty: number;
  @ApiPropertyOptional({ type: [String] }) @IsOptional() @IsArray() @ArrayMaxSize(30) @IsString({ each: true }) modifierOptionIds?: string[];
}

export class QuoteDto {
  @ApiProperty({ enum: ['PICKUP', 'DELIVERY'] }) @IsIn(['PICKUP', 'DELIVERY']) mode: 'PICKUP' | 'DELIVERY';
  @ApiPropertyOptional() @IsOptional() @IsString() @MaxLength(10) pincode?: string | null;
  @ApiProperty({ type: [CartItemDto] }) @IsArray() @ArrayMaxSize(60) @ValidateNested({ each: true }) @Type(() => CartItemDto) items: CartItemDto[];
}

export class OtpStartDto {
  @ApiProperty() @IsString() @MaxLength(20) phone: string;
}

export class OtpVerifyDto {
  @ApiProperty() @IsString() @MaxLength(20) phone: string;
  @ApiProperty() @IsString() @MaxLength(10) code: string;
}

export class AddressDto {
  @ApiProperty() @IsString() @MaxLength(120) line1: string;
  @ApiPropertyOptional() @IsOptional() @IsString() @MaxLength(120) line2?: string | null;
  @ApiPropertyOptional() @IsOptional() @IsString() @MaxLength(120) landmark?: string | null;
  @ApiProperty() @IsString() @MaxLength(10) pincode: string;
  @ApiPropertyOptional() @IsOptional() @IsString() @MaxLength(60) city?: string | null;
}

export class PlaceOrderDto {
  @ApiProperty({ enum: ['PICKUP', 'DELIVERY'] }) @IsIn(['PICKUP', 'DELIVERY']) mode: 'PICKUP' | 'DELIVERY';
  @ApiProperty() @IsString() @MaxLength(80) name: string;
  @ApiPropertyOptional({ type: AddressDto }) @IsOptional() @ValidateNested() @Type(() => AddressDto) address?: AddressDto;
  @ApiPropertyOptional({ description: 'ISO instant from `slots`; omit or null for ASAP' }) @IsOptional() @IsString() @MaxLength(40) slot?: string | null;
  @ApiProperty({ type: [CartItemDto] }) @IsArray() @ArrayMinSize(1) @ArrayMaxSize(60) @ValidateNested({ each: true }) @Type(() => CartItemDto) items: CartItemDto[];
  @ApiProperty({ enum: ['PAY_AT_PICKUP', 'CASH_ON_DELIVERY', 'UPI_ON_DELIVERY'] })
  @IsIn(['PAY_AT_PICKUP', 'CASH_ON_DELIVERY', 'UPI_ON_DELIVERY'])
  paymentMode: 'PAY_AT_PICKUP' | 'CASH_ON_DELIVERY' | 'UPI_ON_DELIVERY';
  @ApiPropertyOptional() @IsOptional() @IsString() @MaxLength(300) note?: string | null;
  @ApiPropertyOptional() @IsOptional() @IsBoolean() marketingConsent?: boolean;
}
