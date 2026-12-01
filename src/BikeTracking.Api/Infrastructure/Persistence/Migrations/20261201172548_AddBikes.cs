using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace BikeTracking.Api.Infrastructure.Persistence.Migrations;

/// <inheritdoc />
public partial class _20261201172548_AddBikes : Migration
{
    /// <inheritdoc />
    protected override void Up(MigrationBuilder migrationBuilder)
    {
        migrationBuilder.AddColumn<long>(
            name: "BikeId",
            table: "Rides",
            type: "INTEGER",
            nullable: true);

        migrationBuilder.AddColumn<long>(
            name: "BikeId",
            table: "RidePresets",
            type: "INTEGER",
            nullable: true);

        migrationBuilder.AddColumn<string>(
            name: "BikeCodeRaw",
            table: "ImportRows",
            type: "TEXT",
            nullable: true);

        migrationBuilder.AddColumn<long>(
            name: "BikeId",
            table: "ImportRows",
            type: "INTEGER",
            nullable: true);

        migrationBuilder.CreateTable(
            name: "Bikes",
            columns: table => new
            {
                BikeId = table.Column<long>(type: "INTEGER", nullable: false)
                    .Annotation("Sqlite:Autoincrement", true),
                RiderId = table.Column<long>(type: "INTEGER", nullable: false),
                Name = table.Column<string>(type: "TEXT", maxLength: 60, nullable: false),
                BikeCode = table.Column<string>(type: "TEXT", maxLength: 4, nullable: false),
                SerialNumber = table.Column<string>(type: "TEXT", maxLength: 60, nullable: true),
                PicturePath = table.Column<string>(type: "TEXT", maxLength: 260, nullable: true),
                StartingMiles = table.Column<decimal>(type: "TEXT", precision: 10, scale: 2, nullable: false),
                IsRetired = table.Column<bool>(type: "INTEGER", nullable: false, defaultValue: false),
                CreatedAtUtc = table.Column<DateTime>(type: "TEXT", nullable: false, defaultValueSql: "CURRENT_TIMESTAMP"),
                UpdatedAtUtc = table.Column<DateTime>(type: "TEXT", nullable: false, defaultValueSql: "CURRENT_TIMESTAMP"),
                Version = table.Column<int>(type: "INTEGER", nullable: false, defaultValue: 1)
            },
            constraints: table =>
            {
                table.PrimaryKey("PK_Bikes", x => x.BikeId);
                table.CheckConstraint("CK_Bikes_BikeCode_Format", "length(\"BikeCode\") = 4 AND \"BikeCode\" NOT GLOB '*[^A-Z]*'");
                table.CheckConstraint("CK_Bikes_StartingMiles_NonNegative", "CAST(\"StartingMiles\" AS REAL) >= 0");
                table.ForeignKey(
                    name: "FK_Bikes_Users_RiderId",
                    column: x => x.RiderId,
                    principalTable: "Users",
                    principalColumn: "UserId",
                    onDelete: ReferentialAction.Cascade);
            });

        migrationBuilder.CreateIndex(
            name: "IX_Rides_BikeId",
            table: "Rides",
            column: "BikeId");

        migrationBuilder.CreateIndex(
            name: "IX_Rides_RiderId_BikeId",
            table: "Rides",
            columns: new[] { "RiderId", "BikeId" });

        migrationBuilder.CreateIndex(
            name: "IX_RidePresets_BikeId",
            table: "RidePresets",
            column: "BikeId");

        migrationBuilder.CreateIndex(
            name: "IX_Bikes_RiderId_BikeCode",
            table: "Bikes",
            columns: new[] { "RiderId", "BikeCode" },
            unique: true);

        migrationBuilder.AddForeignKey(
            name: "FK_RidePresets_Bikes_BikeId",
            table: "RidePresets",
            column: "BikeId",
            principalTable: "Bikes",
            principalColumn: "BikeId",
            onDelete: ReferentialAction.Restrict);

        migrationBuilder.AddForeignKey(
            name: "FK_Rides_Bikes_BikeId",
            table: "Rides",
            column: "BikeId",
            principalTable: "Bikes",
            principalColumn: "BikeId",
            onDelete: ReferentialAction.Restrict);
    }

    /// <inheritdoc />
    protected override void Down(MigrationBuilder migrationBuilder)
    {
        migrationBuilder.DropForeignKey(
            name: "FK_RidePresets_Bikes_BikeId",
            table: "RidePresets");

        migrationBuilder.DropForeignKey(
            name: "FK_Rides_Bikes_BikeId",
            table: "Rides");

        migrationBuilder.DropTable(
            name: "Bikes");

        migrationBuilder.DropIndex(
            name: "IX_Rides_BikeId",
            table: "Rides");

        migrationBuilder.DropIndex(
            name: "IX_Rides_RiderId_BikeId",
            table: "Rides");

        migrationBuilder.DropIndex(
            name: "IX_RidePresets_BikeId",
            table: "RidePresets");

        migrationBuilder.DropColumn(
            name: "BikeId",
            table: "Rides");

        migrationBuilder.DropColumn(
            name: "BikeId",
            table: "RidePresets");

        migrationBuilder.DropColumn(
            name: "BikeCodeRaw",
            table: "ImportRows");

        migrationBuilder.DropColumn(
            name: "BikeId",
            table: "ImportRows");
    }
}
