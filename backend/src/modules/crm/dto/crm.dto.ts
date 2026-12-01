import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { Type } from 'class-transformer';
import {
  IsBoolean,
  IsIn,
  IsInt,
  IsOptional,
  IsString,
  IsUUID,
  Matches,
  Max,
  MaxLength,
  Min,
  MinLength,
  NotEquals,
  ValidateNested,
} from 'class-validator';

export class ConsentDto {
  @ApiPropertyOptional() @IsOptional() @IsBoolean() whatsapp?: boolean;
  @ApiPropertyOptional() @IsOptional() @IsBoolean() sms?: boolean;
  @ApiPropertyOptional() @IsOptional() @IsBoolean() email?: boolean;
}

/** Fields shared by create (name required there) and patch (all optional). */
class CustomerFieldsDto {
  @ApiPropertyOptional({ description: 'Full mobile number; empty string removes it (patch)' })
  @IsOptional()
  @IsString()
  @MaxLength(20)
  phone?: string;

  @ApiPropertyOptional({ description: 'Empty string removes it (patch)' })
  @IsOptional()
  @IsString()
  @MaxLength(120)
  email?: string;

  @ApiPropertyOptional({ example: '2000-11-22', description: 'YYYY-MM-DD; year 2000 when unknown. Empty string removes it' })
  @IsOptional()
  @IsString()
  @Matches(/^(\d{4}-\d{2}-\d{2})?$/, { message: 'birthday must be YYYY-MM-DD' })
  birthday?: string;

  @ApiPropertyOptional({ maxLength: 500 })
  @IsOptional()
  @IsString()
  @MaxLength(500)
  notes?: string;

  @ApiPropertyOptional({ type: ConsentDto })
  @IsOptional()
  @ValidateNested()
  @Type(() => ConsentDto)
  consent?: ConsentDto;
}

export class CreateCustomerDto extends CustomerFieldsDto {
  @ApiProperty({ maxLength: 80 })
  @IsString()
  @MaxLength(80)
  name: string;

  @ApiPropertyOptional({ enum: ['STAFF', 'POS'], description: 'POS when created from the order screen' })
  @IsOptional()
  @IsIn(['STAFF', 'POS'])
  source?: 'STAFF' | 'POS';
}

export class UpdateCustomerDto extends CustomerFieldsDto {
  @ApiPropertyOptional({ maxLength: 80 })
  @IsOptional()
  @IsString()
  @MaxLength(80)
  name?: string;
}

export class CustomerQueryDto {
  @ApiPropertyOptional({ description: 'Name, or the last 4+ digits of the phone' })
  @IsOptional()
  @IsString()
  @MaxLength(60)
  q?: string;

  @ApiPropertyOptional() @IsOptional() @IsString() @MaxLength(40) tier?: string;

  @ApiPropertyOptional({ enum: ['birthday_week', 'lapsed'] })
  @IsOptional()
  @IsIn(['birthday_week', 'lapsed'])
  segment?: 'birthday_week' | 'lapsed';

  @ApiPropertyOptional({ default: 1 })
  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  page?: number;

  @ApiPropertyOptional({ default: 25, maximum: 100 })
  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  @Max(100)
  pageSize?: number;
}

export class LookupQueryDto {
  @ApiProperty({ description: 'Full mobile number' })
  @IsString()
  @MaxLength(20)
  phone: string;
}

export class AdjustPointsDto {
  @ApiProperty({ description: 'Signed; not zero', minimum: -100000, maximum: 100000 })
  @Type(() => Number)
  @IsInt()
  @Min(-100000)
  @Max(100000)
  @NotEquals(0)
  points: number;

  @ApiProperty({ minLength: 3, maxLength: 120 })
  @IsString()
  @MinLength(3)
  @MaxLength(120)
  reason: string;
}

export class EraseDto {
  @ApiProperty({ example: 'ERASE' })
  @IsOptional()
  @IsString()
  confirm?: string;
}

export class SetOrderCustomerDto {
  @ApiProperty({ nullable: true, description: 'Customer id, or null to remove the customer' })
  @IsOptional()
  @IsUUID()
  customerId?: string | null;
}
