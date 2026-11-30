import { ApiProperty } from '@nestjs/swagger';
import { Type } from 'class-transformer';
import { ArrayMaxSize, IsArray, IsBoolean, IsIn, IsInt, IsNumber, Matches, Max, Min, ValidateNested } from 'class-validator';
import { SLOT_MINUTES, SlotMinutes, WEEK_DAYS, WeekDay } from '../reservation-config.types';

const HHMM = /^([01]\d|2[0-3]):[0-5]\d$/;

export class OpeningHoursDto {
  @ApiProperty({ enum: WEEK_DAYS })
  @IsIn(WEEK_DAYS as number[])
  day!: WeekDay;

  @Matches(HHMM) open!: string;
  @Matches(HHMM) close!: string;
}

/** PUT /reservations/config. The full object is required (every field of ReservationConfigValue). */
export class UpdateReservationConfigDto {
  @IsBoolean() enabled!: boolean;
  @IsBoolean() onlineBooking!: boolean;

  @ApiProperty({ enum: SLOT_MINUTES })
  @IsIn(SLOT_MINUTES as unknown as number[])
  slotMinutes!: SlotMinutes;

  @IsInt() @Min(30) @Max(360) durationMinutes!: number;
  @IsInt() @Min(0) @Max(240) holdMinutes!: number;
  @IsInt() @Min(0) @Max(480) autoNoShowAfterMinutes!: number;
  @IsInt() @Min(0) @Max(240) reserveTableBeforeMinutes!: number;
  @IsInt() @Min(0) @Max(480) protectForWalkInMinutes!: number;

  @IsArray()
  @ArrayMaxSize(14)
  @ValidateNested({ each: true })
  @Type(() => OpeningHoursDto)
  openingHours!: OpeningHoursDto[];

  @IsInt() @Min(0) @Max(360) lastBookingBeforeCloseMinutes!: number;
  @IsInt() @Min(1) @Max(50) maxPartyOnline!: number;
  @IsInt() @Min(1) @Max(365) maxDaysAhead!: number;
  @IsInt() @Min(0) @Max(50) depositFromParty!: number;
  @IsNumber() @Min(0) @Max(100000) depositPerPerson!: number;
  @IsInt() @Min(0) @Max(72) reminderHoursBefore!: number;
  @IsInt() @Min(0) @Max(72) freeCancelHoursBefore!: number;
}
