import { ApiProperty } from '@nestjs/swagger';
import { Type } from 'class-transformer';
import {
  ArrayMaxSize,
  ArrayMinSize,
  Equals,
  IsArray,
  IsBoolean,
  IsIn,
  IsInt,
  IsNumber,
  IsString,
  Matches,
  Max,
  MaxLength,
  Min,
  MinLength,
  ValidateNested,
} from 'class-validator';
import { TIP_METHODS, TipMethodKey } from '../hr-config.types';

const KEY = /^[a-z][a-z0-9_]{0,31}$/;

export class HrRoleDto {
  @IsString() @Matches(KEY) key!: string;
  @IsString() @MinLength(1) @MaxLength(40) name!: string;
  @IsNumber() @Min(0) @Max(10) points!: number;
  @IsInt() @Min(0) @Max(50) minPerDay!: number;
}

export class LeaveTypeDto {
  @IsString() @Matches(KEY) key!: string;
  @IsString() @MinLength(1) @MaxLength(40) name!: string;
  @IsNumber() @Min(0) @Max(366) perYear!: number;
  @IsBoolean() paid!: boolean;
}

export class HrTipsDto {
  @ApiProperty({ enum: TIP_METHODS })
  @IsIn(TIP_METHODS as unknown as string[])
  method!: TipMethodKey;

  @IsNumber() @Min(0) @Max(100) houseSharePercentOfService!: number;
  @IsBoolean() includeCashTips!: boolean;
}

/** PUT /hr/config. The full object is required (every field of HrConfigValue). */
export class UpdateHrConfigDto {
  @IsArray()
  @ArrayMinSize(1)
  @ArrayMaxSize(30)
  @ValidateNested({ each: true })
  @Type(() => HrRoleDto)
  roles!: HrRoleDto[];

  @IsArray()
  @ArrayMinSize(1)
  @ArrayMaxSize(20)
  @ValidateNested({ each: true })
  @Type(() => LeaveTypeDto)
  leaveTypes!: LeaveTypeDto[];

  @IsInt() @Min(1) @Max(12) leaveYearStartMonth!: number;
  @Equals(1) weekStartsOn!: 1;
  @IsInt() @Min(0) @Max(120) lateGraceMinutes!: number;
  @IsInt() @Min(0) @Max(240) absentAfterMinutes!: number;
  @IsNumber() @Min(1) @Max(24) dailyOvertimeAfterHours!: number;
  @IsNumber() @Min(1) @Max(168) weeklyOvertimeAfterHours!: number;

  @ValidateNested()
  @Type(() => HrTipsDto)
  tips!: HrTipsDto;

  @IsBoolean() publishViaWhatsapp!: boolean;
}
