import {
  BadRequestException,
  Body,
  Controller,
  Delete,
  Get,
  Param,
  Patch,
  Post,
  Put,
  Query,
  Res,
  UploadedFile,
  UseInterceptors,
} from '@nestjs/common';
import { FileInterceptor } from '@nestjs/platform-express';
import { ApiBearerAuth, ApiBody, ApiConsumes, ApiOperation, ApiTags } from '@nestjs/swagger';
import type { Response } from 'express';
import { ProductsService } from './products.service';
import type { ImportSummary } from './product-import.service';
import {
  CreateProductDto,
  ProductQueryDto,
  ReplaceVariantsDto,
  Set86Dto,
  SetModifierGroupsDto,
  UpdateProductDto,
  UpdateStatusDto,
} from './dto/product.dto';
import { Roles } from '../../common/decorators/roles.decorator';
import { AuthUser, CurrentUser } from '../../common/decorators/current-user.decorator';
import { Can } from '../../common/decorators/can.decorator';
import { CompanyScope } from '../../common/guards/franchise-scope.guard';

@ApiTags('products')
@ApiBearerAuth()
@Controller('products')
export class ProductsController {
  constructor(private readonly products: ProductsService) {}

  @Can('menu.edit', 'VIEW')
  @Get()
  @ApiOperation({ summary: 'List products (search, filter, paginate)' })
  findAll(@Query() q: ProductQueryDto, @CurrentUser() auth: AuthUser) {
    return this.products.findAll(q, auth);
  }

  // static routes before :id
  @Roles('ADMIN')
  @Can('menu.edit', 'VIEW')
  @Get('import/template')
  @ApiOperation({ summary: 'Download Excel import template' })
  async template(@Res() res: Response) {
    const buf = await this.products.importTemplate();
    res.set({
      'Content-Type': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      'Content-Disposition': 'attachment; filename="product-import-template.xlsx"',
    });
    res.send(buf);
  }

  @Can('menu.edit', 'VIEW')
  @Get(':id')
  findOne(@Param('id') id: string, @CurrentUser() auth: AuthUser) {
    return this.products.findOne(id, auth);
  }

  @Roles('ADMIN')
  @Can('menu.central', 'EDIT')
  @CompanyScope()
  @Post()
  @ApiOperation({ summary: 'Create product' })
  create(@Body() dto: CreateProductDto, @CurrentUser() auth: AuthUser) {
    return this.products.create(dto, auth);
  }

  @Can('menu.central', 'EDIT')
  @CompanyScope()
  @Patch(':id')
  update(@Param('id') id: string, @Body() dto: UpdateProductDto) {
    return this.products.update(id, dto);
  }

  @Can('menu.central', 'EDIT')
  @CompanyScope()
  @Put(':id/variants')
  @ApiOperation({ summary: 'Replace the variants of a product (exactly one default if any)' })
  setVariants(@Param('id') id: string, @Body() dto: ReplaceVariantsDto) {
    return this.products.setVariants(id, dto);
  }

  @Can('menu.central', 'EDIT')
  @CompanyScope()
  @Put(':id/modifier-groups')
  @ApiOperation({ summary: 'Replace the modifier groups of a product' })
  setModifierGroups(@Param('id') id: string, @Body() dto: SetModifierGroupsDto) {
    return this.products.setModifierGroups(id, dto);
  }

  @Can('menu.mark86', 'EDIT')
  @Post(':id/86')
  @ApiOperation({ summary: 'Mark a product out of stock (86) or back in stock at the current outlet; notifies the outlet' })
  set86(@Param('id') id: string, @Body() dto: Set86Dto, @CurrentUser() auth: AuthUser) {
    return this.products.set86(id, dto, auth);
  }

  @Roles('ADMIN')
  @Can('menu.central', 'EDIT')
  @CompanyScope()
  @Patch(':id/status')
  @ApiOperation({ summary: 'Activate / deactivate product' })
  setStatus(@Param('id') id: string, @Body() dto: UpdateStatusDto) {
    return this.products.setStatus(id, dto.isActive);
  }

  @Roles('ADMIN')
  @Can('menu.central', 'EDIT')
  @CompanyScope()
  @Delete(':id')
  @ApiOperation({ summary: 'Soft-delete product' })
  remove(@Param('id') id: string) {
    return this.products.remove(id);
  }

  @Roles('ADMIN')
  @Can('menu.central', 'EDIT')
  @CompanyScope()
  @Post(':id/image')
  @ApiConsumes('multipart/form-data')
  @ApiBody({ schema: { type: 'object', properties: { file: { type: 'string', format: 'binary' } } } })
  @UseInterceptors(FileInterceptor('file', { limits: { fileSize: 5 * 1024 * 1024 } }))
  uploadImage(@Param('id') id: string, @UploadedFile() file: Express.Multer.File) {
    if (!file) throw new BadRequestException('Image file required');
    if (!file.mimetype.startsWith('image/')) throw new BadRequestException('File must be an image');
    return this.products.setImage(id, file);
  }

  @Roles('ADMIN')
  @Can('menu.central', 'EDIT')
  @CompanyScope()
  @Post('import')
  @ApiOperation({ summary: 'Bulk import products from .xlsx' })
  @ApiConsumes('multipart/form-data')
  @ApiBody({ schema: { type: 'object', properties: { file: { type: 'string', format: 'binary' } } } })
  @UseInterceptors(FileInterceptor('file', { limits: { fileSize: 10 * 1024 * 1024 } }))
  import(@UploadedFile() file: Express.Multer.File, @CurrentUser() auth: AuthUser): Promise<ImportSummary> {
    if (!file) throw new BadRequestException('Excel file required');
    return this.products.importExcel(file, auth.userId, auth.tenantId);
  }
}
