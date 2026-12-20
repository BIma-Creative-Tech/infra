<#outputformat "plainText">
<#assign requiredActionsText><#if requiredActions??><#list requiredActions><#items as reqActionItem>${msg("requiredAction.${reqActionItem}")}<#sep>, </#sep></#items></#list></#if></#assign>
</#outputformat>
<html lang="id">
<body style="margin:0;padding:0;background:#f4f4f5;">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="background:#f4f4f5;padding:24px 0;">
  <tr><td align="center">
    <table role="presentation" width="560" cellpadding="0" cellspacing="0" style="max-width:560px;width:100%;background:#ffffff;border-radius:8px;font-family:Arial,Helvetica,sans-serif;color:#27272a;">
      <tr><td style="padding:28px 32px 8px 32px;font-size:26px;font-weight:bold;">
        <span style="color:#AD1520;">bct</span><span style="color:#3C3C3B;">One</span>
      </td></tr>
      <tr><td style="padding:8px 32px 0 32px;font-size:20px;font-weight:bold;">${msg("bctoneActivationTitle")}</td></tr>
      <tr><td style="padding:16px 32px 0 32px;font-size:15px;line-height:1.5;">${msg("bctoneActivationIntro", requiredActionsText)}</td></tr>
      <tr><td style="padding:24px 32px;">
        <a href="${link}" style="display:inline-block;background:#AD1520;color:#ffffff;text-decoration:none;font-weight:bold;font-size:15px;padding:12px 24px;border-radius:6px;">${msg("bctoneActivationButton")}</a>
      </td></tr>
      <tr><td style="padding:0 32px;font-size:14px;line-height:1.5;color:#52525b;">${msg("bctoneActivationExpiry", linkExpirationFormatter(linkExpiration))}</td></tr>
      <tr><td style="padding:16px 32px 0 32px;font-size:12px;line-height:1.5;color:#71717a;">${msg("bctoneActivationFallback")}<br><a href="${link}" style="color:#AD1520;word-break:break-all;">${link}</a></td></tr>
      <tr><td style="padding:16px 32px 0 32px;font-size:12px;color:#71717a;">${msg("bctoneActivationIgnore")}</td></tr>
      <tr><td style="padding:24px 32px 28px 32px;font-size:12px;color:#a1a1aa;border-top:1px solid #e4e4e7;">${msg("bctoneFooter")} &middot; <a href="https://bimacreative.tech" style="color:#a1a1aa;">bimacreative.tech</a></td></tr>
    </table>
  </td></tr>
</table>
</body>
</html>
