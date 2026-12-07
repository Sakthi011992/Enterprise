import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { ChannelKind, ChannelProvider } from '@prisma/client';
import { Type } from 'class-transformer';
import { ArrayMaxSize, IsArray, IsBoolean, IsEnum, IsIn, IsInt, IsNumber, IsOptional, IsString, Max, MaxLength, Min } from 'class-validator';

export const PRICE_ROUNDINGS = ['NONE', 'NEAREST_1', 'NEAREST_5', 'NEAREST_10'] as const;

export class CreateChannelDto {
  @ApiProperty({ enum: ChannelKind })
  @IsEnum(ChannelKind)
  kind: ChannelKind;

  @ApiProperty({ enum: ChannelProvider, description: 'URBANPIPER or MOCK for Swiggy/Zomato; NONE for OWN' })
  @IsEnum(ChannelProvider)
  provider: ChannelProvider;
}

export class UpdateChannelDto {
  @ApiPropertyOptional({ enum: ChannelProvider })
  @IsOptional()
  @IsEnum(ChannelProvider)
  provider?: ChannelProvider;

  @ApiPropertyOptional()
  @IsOptional()
  @IsBoolean()
  enabled?: boolean;

  @ApiPropertyOptional({ nullable: true, description: 'Our store id at the provider (location_ref_id)' })
  @IsOptional()
  @IsString()
  @MaxLength(100)
  storeRefId?: string | null;

  @ApiPropertyOptional()
  @IsOptional()
  @IsBoolean()
  autoAccept?: boolean;

  @ApiPropertyOptional({ nullable: true })
  @IsOptional()
  @IsString()
  autoAcceptUserId?: string | null;

  @ApiPropertyOptional({ example: 180 })
  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(30)
  @Max(3600)
  acceptWithinSec?: number;

  @ApiPropertyOptional({ example: 20 })
  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  @Max(240)
  prepMinutes?: number;

  @ApiPropertyOptional()
  @IsOptional()
  @IsBoolean()
  autoReadyOnBump?: boolean;

  @ApiPropertyOptional({ example: 10 })
  @IsOptional()
  @Type(() => Number)
  @IsNumber({ maxDecimalPlaces: 2 })
  @Min(-100)
  @Max(500)
  priceMarkupPercent?: number;

  @ApiPropertyOptional({ enum: [...PRICE_ROUNDINGS] })
  @IsOptional()
  @IsIn(PRICE_ROUNDINGS)
  priceRounding?: string;

  @ApiPropertyOptional({ nullable: true, description: '[{ day: 0..6, open: "11:00", close: "23:30" }]; null = always open' })
  @IsOptional()
  @IsArray()
  hours?: unknown[] | null;

  // ---- OWN only ----
  @ApiPropertyOptional()
  @IsOptional()
  @IsBoolean()
  pickupEnabled?: boolean;

  @ApiPropertyOptional()
  @IsOptional()
  @IsBoolean()
  deliveryEnabled?: boolean;

  @ApiPropertyOptional({ type: [String] })
  @IsOptional()
  @IsArray()
  @ArrayMaxSize(200)
  @IsString({ each: true })
  deliveryPincodes?: string[];

  @ApiPropertyOptional()
  @IsOptional()
  @Type(() => Number)
  @IsNumber({ maxDecimalPlaces: 2 })
  @Min(0)
  deliveryFee?: number;

  @ApiPropertyOptional({ nullable: true })
  @IsOptional()
  @Type(() => Number)
  @IsNumber({ maxDecimalPlaces: 2 })
  @Min(0)
  freeDeliveryAbove?: number | null;

  @ApiPropertyOptional()
  @IsOptional()
  @Type(() => Number)
  @IsNumber({ maxDecimalPlaces: 2 })
  @Min(0)
  minOrder?: number;

  @ApiPropertyOptional()
  @IsOptional()
  @Type(() => Number)
  @IsNumber({ maxDecimalPlaces: 2 })
  @Min(0)
  packagingCharge?: number;

  @ApiPropertyOptional()
  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(0)
  @Max(600)
  deliveryMinutes?: number;

  @ApiPropertyOptional({ description: '0 = ASAP only; n = scheduled orders up to n days ahead' })
  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(0)
  @Max(30)
  scheduleDays?: number;
}

export class PauseChannelDto {
  @ApiProperty({ example: 30 })
  @Type(() => Number)
  @IsInt()
  @Min(1)
  @Max(1440)
  minutes: number;
}

export class PutCredentialsDto {
  @ApiProperty()
  @IsString()
  @MaxLength(200)
  username: string;

  @ApiPropertyOptional({ description: 'Write-only; leave out to keep the saved key' })
  @IsOptional()
  @IsString()
  @MaxLength(500)
  apiKey?: string;

  @ApiPropertyOptional({ nullable: true })
  @IsOptional()
  @IsString()
  @MaxLength(200)
  bizId?: string | null;
}
