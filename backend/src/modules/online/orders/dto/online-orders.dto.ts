import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { Type } from 'class-transformer';
import { IsArray, IsDateString, IsIn, IsInt, IsOptional, IsString, Max, MaxLength, Min } from 'class-validator';
import { CANCEL_REASON_CODES } from '../../online-math';

export class ListOnlineOrdersQueryDto {
  @ApiPropertyOptional({ description: 'One status or a comma-separated list' }) @IsOptional() @IsString() status?: string;
  @ApiPropertyOptional({ description: 'ISO date or datetime (inclusive)' }) @IsOptional() @IsDateString() from?: string;
  @ApiPropertyOptional({ description: 'ISO date or datetime (exclusive)' }) @IsOptional() @IsDateString() to?: string;
  @ApiPropertyOptional({ enum: ['SWIGGY', 'ZOMATO', 'OWN'] }) @IsOptional() @IsIn(['SWIGGY', 'ZOMATO', 'OWN']) kind?: 'SWIGGY' | 'ZOMATO' | 'OWN';
}

export class MapLineDto {
  @ApiProperty() @Type(() => Number) @IsInt() @Min(0) index: number;
  @ApiProperty() @IsString() productId: string;
  @ApiPropertyOptional() @IsOptional() @IsString() variantId?: string | null;
  @ApiPropertyOptional({ type: [String] }) @IsOptional() @IsArray() @IsString({ each: true }) modifierOptionIds?: string[];
}

export class AcceptOnlineOrderDto {
  @ApiPropertyOptional({ description: 'Defaults to the channel prep time' })
  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  @Max(240)
  prepMinutes?: number;
}

export class RejectOnlineOrderDto {
  @ApiProperty({ enum: CANCEL_REASON_CODES }) @IsIn([...CANCEL_REASON_CODES]) reasonCode: string;
  @ApiPropertyOptional() @IsOptional() @IsString() @MaxLength(300) message?: string;
}

export class CancelOnlineOrderDto extends RejectOnlineOrderDto {}

export class DispatchOnlineOrderDto {
  @ApiPropertyOptional() @IsOptional() @IsString() @MaxLength(80) riderName?: string;
  @ApiPropertyOptional() @IsOptional() @IsString() @MaxLength(20) riderPhone?: string;
}

export class CompleteOnlineOrderDto {
  @ApiPropertyOptional({ enum: ['CASH', 'UPI'] }) @IsOptional() @IsIn(['CASH', 'UPI']) tender?: 'CASH' | 'UPI';
}
